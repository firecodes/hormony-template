import { map, mapCommon, MapComponent } from '@kit.MapKit';
import { AsyncCallback } from '@kit.BasicServicesKit';
import { ShopPoi, TravelMapOptions } from '../model/Index';

@ComponentV2
export struct CommonMap {
  @Param @Require travelMapOptions: TravelMapOptions;
  private mapOptions?: mapCommon.MapOptions;
  private callback?: AsyncCallback<map.MapComponentController>;
  private mapController?: map.MapComponentController;
  private mapEventManager?: map.MapEventManager;

  aboutToAppear(): void {
    let location = {
      target: {
        latitude: this.travelMapOptions.location.latitude ?? 0,
        longitude: this.travelMapOptions.location.longitude ?? 0,
      },
      zoom: this.travelMapOptions.zoom,
    } as mapCommon.CameraPosition;

    this.mapOptions = {
      position: location,
      myLocationControlsEnabled: true,
      compassControlsEnabled: false,
    };

    let locationButtonClick = () => {
      let cameraUpdate: map.CameraUpdate = map.newCameraPosition(location);
      // 1000ms内移动相机到mark点位置
      this.mapController?.animateCamera(cameraUpdate, this.travelMapOptions.cameraSpeed);
    };

    // 地图初始化的回调
    this.callback = async (err, mapController) => {
      if (!err) {
        // 获取地图的控制器类，用来操作地图
        this.mapController = mapController;
        this.mapController?.setMyLocationEnabled(true);
        this.mapEventManager = this.mapController.getEventManager();
        this.drawBuilding();
        this.travelMapOptions.registerFocus?.((shop: ShopPoi) => {
          this.focusShop(shop);
        });
        this.mapController.on('pointAnnotationClick', this.travelMapOptions.pointClickCallBack);
        this.mapEventManager?.on('myLocationButtonClick', locationButtonClick);
      }
    };
  }

  async drawBuilding() {
    await this.addTenantAnnotation();
    let shops = this.travelMapOptions.shops ?? [];
    for (let i = 0; i < shops.length; i++) {
      await this.addShopAnnotation(shops[i]);
    }
  }

  private async addTenantAnnotation() {
    let pointAnnotationOptions: mapCommon.PointAnnotationParams = {
      position: {
        latitude: Number(this.travelMapOptions.location.latitude) ?? 0,
        longitude: Number(this.travelMapOptions.location.longitude) ?? 0,
      },
      repeatable: true,
      collisionRule: mapCommon.CollisionRule.NAME,
      titles: [{
        content: this.travelMapOptions.titleOptions.name,
        strokeColor: this.travelMapOptions.titleOptions.strokeColor,
        strokeWidth: 2,
        fontStyle: mapCommon.FontStyle.BOLD,
      },
      ],
      icon: $r('app.media.point'),
      showIcon: true,
      forceVisible: false,
      minZoom: 2,
      maxZoom: 18,
      visible: true,
      zIndex: 5,
    };
    await this.mapController?.addPointAnnotation(pointAnnotationOptions);
  }

  private async addShopAnnotation(shop: ShopPoi) {
    let pointAnnotationOptions: mapCommon.PointAnnotationParams = {
      position: {
        latitude: shop.location.latitude,
        longitude: shop.location.longitude,
      },
      repeatable: true,
      collisionRule: mapCommon.CollisionRule.NAME,
      titles: [{
        content: shop.name,
        strokeColor: 0xFFFFFFFF,
        strokeWidth: 2,
        fontStyle: mapCommon.FontStyle.BOLD,
      },
      ],
      icon: $r('app.media.point'),
      showIcon: true,
      forceVisible: false,
      minZoom: 2,
      maxZoom: 18,
      visible: true,
      zIndex: 4,
    };
    await this.mapController?.addPointAnnotation(pointAnnotationOptions);
  }

  focusShop(shop: ShopPoi): void {
    let position = {
      target: {
        latitude: shop.location.latitude,
        longitude: shop.location.longitude,
      },
      zoom: 14,
    } as mapCommon.CameraPosition;
    let cameraUpdate: map.CameraUpdate = map.newCameraPosition(position);
    this.mapController?.animateCamera(cameraUpdate, this.travelMapOptions.cameraSpeed);
  }

  // 页面每次显示时触发一次，包括路由过程、应用进入前台等场景，仅@Entry装饰的自定义组件生效
  onPageShow(): void {
    // 将地图切换到前台
    if (this.mapController !== undefined) {
      this.mapController.show();
    }
  }

  // 页面每次隐藏时触发一次，包括路由过程、应用进入后台等场景，仅@Entry装饰的自定义组件生效。
  onPageHide(): void {
    // 将地图切换到后台
    if (this.mapController !== undefined) {
      this.mapController.hide();
    }
  }

  build() {
    Column() {
      MapComponent({
        mapOptions: this.mapOptions,
        mapCallback: this.callback,
      })
        .width('100%');
    }.borderRadius(8).clip(true).height(this.travelMapOptions.height);
  }
}