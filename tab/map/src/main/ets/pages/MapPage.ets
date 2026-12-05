import { Constants, NavPathName } from 'constant';
import { common, Want } from '@kit.AbilityKit';
import { TenantInfo } from 'type';
import { CommonMap, ShopPoi } from 'travel_map';
import { nearbyShops } from '../model/ShopMock';

@ComponentV2
export struct MapPage {
  @Local isShow: boolean = true;
  @Local tenantInfo: TenantInfo | undefined = AppStorage.get('tenantInfo');
  @Local tiltGesturesEnabled: boolean = false;
  @Local shopList: ShopPoi[] = nearbyShops(
    Number((AppStorage.get('tenantInfo') as TenantInfo | undefined)?.position[1]) || 0,
    Number((AppStorage.get('tenantInfo') as TenantInfo | undefined)?.position[0]) || 0,
  );
  @Local selectedShopId: string = '';
  @Local windowTopHeight: number = AppStorage.get('windowTopHeight') as number || 0;
  @Consumer('mainPathStack') mainPathStack: NavPathStack = new NavPathStack();
  private focusShopFn?: (shop: ShopPoi) => void;
  private pendingShop?: ShopPoi;

  aboutToAppear(): void {
    let latitude = Number(this.tenantInfo?.position[1]) || 0;
    let longitude = Number(this.tenantInfo?.position[0]) || 0;
    this.shopList = nearbyShops(latitude, longitude);
  }

  @Builder
  ShopListBuilder() {
    List({ space: 8 }) {
      ForEach(this.shopList, (shop: ShopPoi) => {
        ListItem() {
          Column({ space: 4 }) {
            Text(shop.name)
              .fontSize(14)
              .fontWeight(500)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(shop.address)
              .fontSize(11)
              .fontColor(Color.Gray)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .width(132)
          .padding(10)
          .backgroundColor(this.selectedShopId === shop.id ? '#007DFF' : Color.White)
          .borderRadius(8)
        }
        .onClick(() => {
          this.selectShop(shop);
        })
      }, (shop: ShopPoi) => shop.id)
    }
    .listDirection(Axis.Horizontal)
    .width(Constants.FULL_SCREEN)
    .height(64)
    .padding({ left: 16, right: 16 })
    .scrollBar(BarState.Off)
  }

  @Builder
  TenantInfoBuilder() {
    Column() {
      Flex() {
        Text(`${this.tenantInfo?.appName}`).fontSize(18).fontWeight(500);
      };

      Text(`${this.tenantInfo?.introduction}`)
        .fontSize(12)
        .fontColor(Color.Gray)
        .margin({ top: 16 })
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis });

      Row({ space: 12 }) {
        Button('民宿详情', { type: ButtonType.Normal })
          .backgroundColor('#007DFF')
          .layoutWeight(1)
          .fontColor($r('sys.color.font_on_primary'))
          .borderRadius($r('sys.float.corner_radius_level4'))
          .fontSize($r('sys.float.Body_L'))
          .onClick(() => {
            this.mainPathStack.pushPathByName(NavPathName.HOTEL, null, false);
          });
        Button('导航', { type: ButtonType.Normal })
          .backgroundColor(Color.White)
          .fontColor(Color.Black)
          .layoutWeight(1)
          .fontSize($r('sys.float.Body_L'))
          .border({ width: 1, color: Color.Black, radius: $r('sys.float.corner_radius_level4') })
          .onClick(() => {
            this.routeToPetal();
          });
      }.width(Constants.FULL_SCREEN).justifyContent(FlexAlign.SpaceBetween).margin({ top: 16 });
    }
    .width(Constants.FULL_SCREEN)
    .height(160)
    .backgroundColor(Color.White)
    .padding(16)
    .borderRadius({ topLeft: 8, topRight: 8 })
    .gesture(
      SwipeGesture({ direction: SwipeDirection.Vertical })
        .onAction((event: GestureEvent) => {
          if (event) {
            this.isShow = false;
          }
        }),
    )
    .transition(TransitionEffect.OPACITY.animation({ duration: 500, curve: Curve.Ease }));
  }

  build() {
    NavDestination() {
      Stack() {
        CommonMap(
          {
            travelMapOptions: {
              location: {
                latitude: Number(this.tenantInfo?.position[1]),
                longitude: Number(this.tenantInfo?.position[0]),
              },
              icon: $r('app.media.point'),
              titleOptions: {
                name: this.tenantInfo?.appName ?? '',
                strokeColor: 0xFFFFFFFF,
              },
              cameraSpeed: 1000,
              zoom: 10,
              height: '100%',
              shops: this.shopList,
              registerFocus: (focus: (shop: ShopPoi) => void) => {
                this.focusShopFn = focus;
                if (this.pendingShop !== undefined) {
                  focus(this.pendingShop);
                  this.pendingShop = undefined;
                }
              },
              pointClickCallBack: () => {
                this.isShow = true;
              },
            },
          },
        )
          .width(Constants.FULL_SCREEN)
          .height(Constants.FULL_SCREEN);

        Column() {
          this.ShopListBuilder();

          Blank();

          if (this.isShow) {
            this.TenantInfoBuilder();
          }
        }
        .width(Constants.FULL_SCREEN)
        .height(Constants.FULL_SCREEN)
        .padding({ top: this.windowTopHeight + 8 })
        .hitTestBehavior(HitTestMode.Transparent);
      }
      .width(Constants.FULL_SCREEN)
      .height(Constants.FULL_SCREEN);
    }.hideTitleBar(true);
  }

  selectShop(shop: ShopPoi): void {
    this.selectedShopId = shop.id;
    this.isShow = false;
    if (this.focusShopFn !== undefined) {
      this.focusShopFn(shop);
    } else {
      this.pendingShop = shop;
    }
  }

  routeToPetal() {
    let petalMapWant: Want = {
      bundleName: 'com.huawei.hmos.maps.app',
      uri: 'maps://routes',
      parameters: {
        linkSource: 'com.atomicservice.5765880207855657821',
        destinationLatitude: Number(this.tenantInfo?.position[1]) ?? 0,
        destinationLongitude: Number(this.tenantInfo?.position[0]) ?? 0,
        destinationName: this.tenantInfo?.appName ?? '',
      },
    };
    let context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.startAbility(petalMapWant);
  }
}
