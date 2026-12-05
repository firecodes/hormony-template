export interface TravelMapOptions {
  location: Location,
  icon: ResourceStr,
  titleOptions: TitleOptions,
  cameraSpeed: number,
  zoom: number,
  height: number | string,
  pointClickCallBack: ()=> void,
  shops?: ShopPoi[],
  registerFocus?: (focus: (shop: ShopPoi) => void) => void,
}

export interface Location {
  latitude: number,
  longitude: number,
}

export interface TitleOptions {
  name: string,
  strokeColor: number
}

export interface ShopPoi {
  id: string,
  name: string,
  address: string,
  location: Location,
}
