import { webview } from '@kit.ArkWeb';
import { ShopPoi, TravelMapOptions } from 'travel_map';

@ComponentV2
export struct FallbackMap {
  @Param @Require travelMapOptions: TravelMapOptions;
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    this.travelMapOptions.registerFocus?.((shop: ShopPoi) => {
      this.focusShop(shop);
    });
  }

  build() {
    Web({
      src: $rawfile('fallback_map.html'),
      controller: this.controller,
    })
      .width('100%')
      .height('100%')
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .mixedMode(MixedMode.All)
      .onPageEnd(() => {
        let shops = this.travelMapOptions.shops ?? [];
        this.controller.runJavaScript(`setCenter(${this.travelMapOptions.location.latitude},${this.travelMapOptions.location.longitude})`);
        this.controller.runJavaScript(`window.__shops = ${JSON.stringify(shops)}; if (window.setShops) window.setShops(window.__shops);`);
      })
  }

  private focusShop(shop: ShopPoi): void {
    this.controller.runJavaScript(`focusShop(${shop.location.latitude},${shop.location.longitude})`);
  }
}
