// Khung dọc 9:16 (bản TikTok): sân khấu vẫn rộng 1920 như bản ngang, thu nhỏ VS lần, cắt lấy giữa; sân khấu cao HV.
// Entry index-product-916.ts nạp vert.ts trước mọi cảnh. Mỗi cảnh chỉ đổi vị trí phần tự do (chữ, icon, ô) khi V.
export const V = (globalThis as { ROOST_VERT?: boolean }).ROOST_VERT === true;
export const VS = 0.82;
export const HV = V ? Math.round(1920 / VS) : 1080;
export const VCAP = 1290;
export const vv = <A,>(a: A, b: A): A => (V ? b : a);
