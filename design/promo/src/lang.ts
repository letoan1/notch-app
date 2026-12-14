// Ngôn ngữ chữ trên màn hình của phim ra mắt. Mặc định tiếng Việt; entry index-product-en.ts nạp lang-en trước mọi cảnh.
export const EN = (globalThis as { ROOST_LANG?: string }).ROOST_LANG === 'en';
export const T = (vi: string, en: string) => (EN ? en : vi);
