import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';

const TAG = 'CameraHelper';

/**
 * 相机能力封装：仅负责选设备/建流/拍照/释放，不持有 UI 状态。
 * cameraPosition 作为业务意图由调用方传入并持久化，物理 cameraId 不做硬编码。
 */
export class CameraHelper {
  private context: common.UIAbilityContext;
  private cameraManager: camera.CameraManager | undefined = undefined;
  private cameraInput: camera.CameraInput | undefined = undefined;
  private previewOutput: camera.PreviewOutput | undefined = undefined;
  private photoOutput: camera.PhotoOutput | undefined = undefined;
  private photoSession: camera.PhotoSession | undefined = undefined;
  private currentCamera: camera.CameraDevice | undefined = undefined;
  private pendingCapture: ((buffer: ArrayBuffer) => void) | undefined = undefined;
  private capturing: boolean = false;
  private lastError: string = '';

  private photoCallback = (err: BusinessError, photo: camera.Photo): void => {
    if (err !== undefined && err.code !== 0) {
      console.error(`${TAG} photoAvailable error=${err.code}`);
      this.capturing = false;
      return;
    }
    if (photo === undefined || photo.main === undefined) {
      this.capturing = false;
      return;
    }
    const photoImage: image.Image = photo.main;
    console.info(`${TAG} photoAvailable main received`);
    try {
      photoImage.getComponent(image.ComponentType.JPEG,
        (compErr: BusinessError, component: image.Component): void => {
          // 真机上 err 实际可能是 number（0=成功）或 BusinessError，component 有效且有 buffer 即视为成功。
          const hasBuffer: boolean = component !== undefined && component.byteBuffer !== undefined;
          try {
            if (hasBuffer) {
              // 复制出独立 buffer，image.release 后原 byteBuffer 不再保证有效。
              const copied: ArrayBuffer = component.byteBuffer.slice(0);
              const resolve = this.pendingCapture;
              this.pendingCapture = undefined;
              console.info(`${TAG} photo captured, bytes=${copied.byteLength}`);
              resolve?.(copied);
            } else {
              console.error(`${TAG} getComponent failed in callback, err=${JSON.stringify(compErr)}`);
              const resolve = this.pendingCapture;
              this.pendingCapture = undefined;
              resolve?.(new ArrayBuffer(0));
            }
          } finally {
            photoImage.release();
            this.capturing = false;
          }
        });
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      console.error(`${TAG} getComponent failed, code=${e.code}`);
      photoImage.release();
      this.capturing = false;
    }
  };

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  isReady(): boolean {
    return this.photoSession !== undefined && this.photoOutput !== undefined;
  }

  getLastError(): string {
    return this.lastError;
  }

  /** 选设备：按 cameraPosition + 内置连接类型，同位置多候选时不依赖数组顺序兜底。 */
  private findCamera(cameras: camera.CameraDevice[], position: camera.CameraPosition): camera.CameraDevice | undefined {
    const candidates: camera.CameraDevice[] = cameras.filter((device: camera.CameraDevice) => {
      return device.cameraPosition === position &&
        device.connectionType === camera.ConnectionType.CAMERA_CONNECTION_BUILT_IN;
    });
    if (candidates.length === 0) {
      return undefined;
    }
    if (candidates.length === 1) {
      return candidates[0];
    }
    const defaultCameras: camera.CameraDevice[] = candidates.filter((device: camera.CameraDevice) => {
      return device.cameraType === camera.CameraType.CAMERA_TYPE_DEFAULT;
    });
    return defaultCameras.length === 1 ? defaultCameras[0] : undefined;
  }

  private getPreviewProfile(profiles: camera.Profile[]): camera.Profile | undefined {
    let best: camera.Profile | undefined = undefined;
    let maxWidth: number = 0;
    for (let i = 0; i < profiles.length; i++) {
      const profile: camera.Profile = profiles[i];
      const ratio: number = profile.size.width / profile.size.height;
      if (Math.abs(ratio - 4 / 3) <= 0.1 && profile.size.width > maxWidth) {
        maxWidth = profile.size.width;
        best = profile;
      }
    }
    return best;
  }

  private getPhotoProfile(profiles: camera.Profile[]): camera.Profile | undefined {
    let best: camera.Profile | undefined = undefined;
    let maxWidth: number = 0;
    for (let i = 0; i < profiles.length; i++) {
      if (profiles[i].size.width > maxWidth) {
        maxWidth = profiles[i].size.width;
        best = profiles[i];
      }
    }
    return best;
  }

  /**
   * 建流：Surface → PreviewOutput + PhotoOutput → PhotoSession。
   * 切换前后摄前调用方必须先 release()，禁止在运行中的 Session 上增量改。
   */
  async init(surfaceId: string, position: camera.CameraPosition): Promise<boolean> {
    this.lastError = '';
    if (surfaceId.length === 0) {
      this.lastError = '预览画布未就绪';
      console.error(`${TAG} empty surfaceId`);
      return false;
    }
    await this.release();
    try {
      this.cameraManager = camera.getCameraManager(this.context);
      const cameras: camera.CameraDevice[] = this.cameraManager.getSupportedCameras();
      const target: camera.CameraDevice | undefined = this.findCamera(cameras, position);
      if (!target) {
        this.lastError = '该方向没有可用相机，请尝试切换镜头';
        console.error(`${TAG} no camera for position=${position}`);
        return false;
      }
      const sceneMode: camera.SceneMode = camera.SceneMode.NORMAL_PHOTO;
      const modes: camera.SceneMode[] = this.cameraManager.getSupportedSceneModes(target);
      if (modes.indexOf(sceneMode) < 0) {
        this.lastError = '设备不支持拍照模式';
        console.error(`${TAG} photo mode not supported`);
        return false;
      }
      const capability: camera.CameraOutputCapability =
        this.cameraManager.getSupportedOutputCapability(target, sceneMode);
      const previewProfile: camera.Profile | undefined = this.getPreviewProfile(capability.previewProfiles);
      const photoProfile: camera.Profile | undefined = this.getPhotoProfile(capability.photoProfiles);
      if (!previewProfile || !photoProfile) {
        this.lastError = '设备不支持所需的预览/拍照分辨率';
        console.error(`${TAG} no supported profile`);
        return false;
      }

      this.cameraInput = this.cameraManager.createCameraInput(target);
      await this.cameraInput.open();
      this.previewOutput = this.cameraManager.createPreviewOutput(previewProfile, surfaceId);
      this.photoOutput = this.cameraManager.createPhotoOutput(photoProfile);
      this.photoOutput.on('photoAvailable', this.photoCallback);

      const session: camera.Session = this.cameraManager.createSession(sceneMode);
      this.photoSession = session as camera.PhotoSession;
      this.photoSession.beginConfig();
      // 顺序必须是 addInput 在 canAddOutput 之前，否则 canAddOutput 检查失败。
      this.photoSession.addInput(this.cameraInput);
      if (!this.photoSession.canAddOutput(this.previewOutput) ||
        !this.photoSession.canAddOutput(this.photoOutput)) {
        this.lastError = '预览/拍照流无法加入会话';
        console.error(`${TAG} canAddOutput failed`);
        await this.release();
        return false;
      }
      this.photoSession.addOutput(this.previewOutput);
      this.photoSession.addOutput(this.photoOutput);
      await this.photoSession.commitConfig();
      await this.photoSession.start();
      this.currentCamera = target;
      console.info(`${TAG} started cameraId=${target.cameraId}, position=${target.cameraPosition}`);
      return true;
    } catch (error) {
      const e: BusinessError = error as BusinessError;
      this.lastError = `相机初始化失败（${e.code}）`;
      console.error(`${TAG} init failed, code=${e.code}, message=${e.message}`);
      await this.release();
      return false;
    }
  }

  /** 拍照：返回优化前的原始 JPEG buffer，方向按设备角度换算，前摄按能力使能镜像。 */
  capture(position: camera.CameraPosition): Promise<ArrayBuffer> {
    return new Promise<ArrayBuffer>((resolve: (buffer: ArrayBuffer) => void): void => {
      if (!this.photoOutput || !this.isReady() || this.capturing) {
        resolve(new ArrayBuffer(0));
        return;
      }
      this.capturing = true;
      this.pendingCapture = resolve;
      try {
        const rotation: camera.ImageRotation = this.photoOutput.getPhotoRotation(0);
        const mirror: boolean = position === camera.CameraPosition.CAMERA_POSITION_FRONT &&
          this.photoOutput.isMirrorSupported();
        this.photoOutput.capture({ rotation: rotation, mirror: mirror });
      } catch (error) {
        const e: BusinessError = error as BusinessError;
        console.error(`${TAG} capture failed, code=${e.code}`);
        this.pendingCapture = undefined;
        this.capturing = false;
        resolve(new ArrayBuffer(0));
      }
    });
  }

  getCurrentPosition(): camera.CameraPosition | undefined {
    return this.currentCamera?.cameraPosition;
  }

  /** 释放顺序：stop → Output.release → Input.close → session.release，各步独立兜底。 */
  async release(): Promise<void> {
    const session: camera.PhotoSession | undefined = this.photoSession;
    const input: camera.CameraInput | undefined = this.cameraInput;
    const preview: camera.PreviewOutput | undefined = this.previewOutput;
    const photo: camera.PhotoOutput | undefined = this.photoOutput;
    this.photoSession = undefined;
    this.cameraInput = undefined;
    this.previewOutput = undefined;
    this.photoOutput = undefined;
    this.currentCamera = undefined;
    this.pendingCapture = undefined;
    this.capturing = false;

    try {
      await session?.stop();
    } catch (error) {
      console.error(`${TAG} stop failed`);
    }
    try {
      if (photo) {
        photo.off('photoAvailable', this.photoCallback);
        await photo.release();
      }
    } catch (error) {
      console.error(`${TAG} photoOutput release failed`);
    }
    try {
      await preview?.release();
    } catch (error) {
      console.error(`${TAG} previewOutput release failed`);
    }
    try {
      await input?.close();
    } catch (error) {
      console.error(`${TAG} cameraInput close failed`);
    }
    try {
      await session?.release();
    } catch (error) {
      console.error(`${TAG} session release failed`);
    }
  }
}
