import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { camera } from '@kit.CameraKit';
import { Constants, NavPathName } from 'constant';
import { TitleBar } from 'component';
import { https } from 'network';
import { CameraHelper, optimizePhoto } from 'util';

const TAG = 'CameraPage';

@Builder
export function CameraPageBuilder() {
  CameraPage();
}

@ComponentV2
export struct CameraPage {
  @Consumer('mainPathStack') mainPathStack: NavPathStack = new NavPathStack();
  @Local isAuthorized: boolean = false;
  @Local isCameraReady: boolean = false;
  @Local isCapturing: boolean = false;
  @Local previewPixelMap: image.PixelMap | undefined = undefined;
  @Local savedPath: string = '';
  @Local tip: string = '点击下方快门拍照';

  private context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
  private cameraHelper: CameraHelper = new CameraHelper(this.context);
  private xComponentController: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private requestedPosition: camera.CameraPosition = camera.CameraPosition.CAMERA_POSITION_BACK;

  aboutToAppear(): void {
    this.requestPermission();
  }

  async aboutToDisappear(): Promise<void> {
    this.previewPixelMap?.release();
    this.previewPixelMap = undefined;
    await this.cameraHelper.release();
  }

  async requestPermission(): Promise<void> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(this.context, ['ohos.permission.CAMERA']);
      this.isAuthorized = result.authResults.length > 0 && result.authResults[0] === 0;
      if (!this.isAuthorized) {
        this.tip = '请授予相机权限后重试';
        return;
      }
      this.tryInitCamera();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`${TAG} requestPermission failed, code=${err.code}`);
      this.tip = '相机权限申请失败';
    }
  }

  onSurfaceLoad(): void {
    this.surfaceId = this.xComponentController.getXComponentSurfaceId();
    console.info(`${TAG} onSurfaceLoad surfaceId=${this.surfaceId}`);
    this.tryInitCamera();
  }

  /** 授权与 Surface 两者就绪后才建流；重复调用由 isCameraReady 拦截。 */
  async tryInitCamera(): Promise<void> {
    if (!this.isAuthorized || this.surfaceId.length === 0 || this.isCameraReady) {
      return;
    }
    this.isCameraReady = true;
    const ok: boolean = await this.cameraHelper.init(this.surfaceId, this.requestedPosition);
    if (!ok) {
      this.isCameraReady = false;
      this.tip = this.cameraHelper.getLastError() || '相机初始化失败';
      return;
    }
    this.tip = '点击快门拍照';
  }

  async switchCamera(): Promise<void> {
    if (!this.isCameraReady) {
      return;
    }
    const next: camera.CameraPosition = this.requestedPosition === camera.CameraPosition.CAMERA_POSITION_BACK ?
      camera.CameraPosition.CAMERA_POSITION_FRONT : camera.CameraPosition.CAMERA_POSITION_BACK;
    await this.cameraHelper.release();
    this.isCameraReady = false;
    this.requestedPosition = next;
    await this.tryInitCamera();
  }

  async takePhoto(): Promise<void> {
    if (!this.isCameraReady || this.isCapturing) {
      this.getUIContext().getPromptAction().showToast({ message: this.tip });
      return;
    }
    this.isCapturing = true;
    this.tip = '拍照中...';
    try {
      const raw: ArrayBuffer = await this.cameraHelper.capture(this.requestedPosition);
      if (raw.byteLength === 0) {
        this.tip = '拍照失败，请重试';
        return;
      }
      const optimized: ArrayBuffer = await optimizePhoto(raw);
      await this.showAndSave(optimized);
      this.tip = `已保存并上传（Mock）：${this.savedPath}`;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      console.error(`${TAG} takePhoto failed, code=${err.code}`);
      this.tip = '照片处理失败';
    } finally {
      this.isCapturing = false;
    }
  }

  async showAndSave(buffer: ArrayBuffer): Promise<void> {
    // 用优化后的 buffer 直接生成预览 PixelMap，避免为显示再读文件。
    const source: image.ImageSource = image.createImageSource(buffer);
    const pixelMap: image.PixelMap = await source.createPixelMap();
    this.previewPixelMap?.release();
    this.previewPixelMap = pixelMap;
    source.release();

    const fileName: string = `homestay_${Date.now()}.jpg`;
    const filePath: string = `${this.context.filesDir}/${fileName}`;
    const file: fileIo.File = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    try {
      fileIo.writeSync(file.fd, buffer);
    } finally {
      fileIo.closeSync(file);
    }
    AppStorage.setOrCreate('lastCameraPhoto', filePath);
    this.savedPath = filePath;
    const res = await https.uploadPhoto(filePath, fileName);
    console.info(`${TAG} upload result code=${res.code}`);
  }

  build() {
    NavDestination() {
      Column() {
        TitleBar({
          isShowBack: true, title: '房源拍照', clickEvent: () => {
            this.mainPathStack.pop();
          },
        });

        Stack({ alignContent: Alignment.Bottom }) {
          if (this.isAuthorized) {
            XComponent({
              id: 'camera_preview',
              type: XComponentType.SURFACE,
              controller: this.xComponentController,
            })
              .onLoad(() => {
                this.onSurfaceLoad();
              })
              .width(Constants.FULL_SCREEN)
              .height(Constants.FULL_SCREEN)
              .backgroundColor(Color.Black);
          } else {
            Column() {
              Text(this.tip).fontColor(Color.White).fontSize(14);
            }
            .width(Constants.FULL_SCREEN)
            .height(Constants.FULL_SCREEN)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(Color.Black);
          }

          if (this.previewPixelMap) {
            Column() {
              Image(this.previewPixelMap)
                .width(96)
                .height(96)
                .objectFit(ImageFit.Cover)
                .borderRadius(8);
              Text('优化后照片').fontSize(11).fontColor(Color.White).margin({ top: 4 });
            }
            .padding(10)
            .backgroundColor('#99000000')
            .borderRadius(12)
            .position({ x: 8, y: 8 });
          }

          Column() {
            Text(this.tip)
              .fontSize(12)
              .fontColor(Color.White)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ bottom: 10 });

            Row({ space: 32 }) {
              Button('切换镜头')
                .fontSize(13)
                .backgroundColor('#66000000')
                .onClick(() => this.switchCamera());

              Button()
                .width(70)
                .height(70)
                .borderRadius(35)
                .backgroundColor('#FFFFFF')
                .onClick(() => this.takePhoto())
                .enabled(this.isCameraReady && !this.isCapturing);

              Button('重拍')
                .fontSize(13)
                .backgroundColor('#66000000')
                .onClick(() => {
                  this.previewPixelMap?.release();
                  this.previewPixelMap = undefined;
                  this.savedPath = '';
                  this.tip = '点击快门拍照';
                });
            }
            .justifyContent(FlexAlign.Center);
          }
          .width(Constants.FULL_SCREEN)
          .padding({ bottom: 24, top: 12 })
          .backgroundColor('#00000000');
        }
        .layoutWeight(1)
        .backgroundColor(Color.Black);
      }
      .width(Constants.FULL_SCREEN)
      .height(Constants.FULL_SCREEN)
      .backgroundColor(Color.Black);
    }
    .height(Constants.FULL_SCREEN)
    .hideTitleBar(true);
  }
}
