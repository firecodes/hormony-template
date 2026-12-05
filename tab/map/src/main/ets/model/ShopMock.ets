import { ShopPoi } from 'travel_map';

interface ShopSeed {
  name: string,
  address: string,
  offsetLat: number,
  offsetLng: number,
}

const SHOP_SEEDS: ShopSeed[] = [
  { name: '街角便利店', address: '民宿周边 · 约 120 米', offsetLat: 0.0011, offsetLng: 0.0009 },
  { name: '山野咖啡', address: '民宿周边 · 约 200 米', offsetLat: -0.0008, offsetLng: 0.0017 },
  { name: '本地菜馆', address: '民宿周边 · 约 300 米', offsetLat: 0.0018, offsetLng: -0.0014 },
  { name: '社区药房', address: '民宿周边 · 约 450 米', offsetLat: -0.0016, offsetLng: -0.0022 },
  { name: '生鲜超市', address: '民宿周边 · 约 600 米', offsetLat: 0.0027, offsetLng: 0.0012 },
];

export function nearbyShops(latitude: number, longitude: number): ShopPoi[] {
  let shops: ShopPoi[] = [];
  for (let i = 0; i < SHOP_SEEDS.length; i++) {
    let seed = SHOP_SEEDS[i];
    shops.push({
      id: `shop-${i}`,
      name: seed.name,
      address: seed.address,
      location: {
        latitude: latitude + seed.offsetLat,
        longitude: longitude + seed.offsetLng,
      },
    });
  }
  return shops;
}
