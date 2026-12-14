// Entry bản dọc 9:16 (TikTok) của video ra mắt: nhịp 100 BPM và cờ khung dọc phải nạp trước GuideCut và các cảnh.
// npx remotion render src/index-product-916.ts Product916 ../video/<tên>.mp4
import './tempo100';
import './vert';
import { registerRoot } from 'remotion';
import { ProductRoot } from './ProductRoot';

registerRoot(ProductRoot);
