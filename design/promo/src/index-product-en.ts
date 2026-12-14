// Entry bản tiếng Anh của video ra mắt: nhịp 100 BPM và chữ tiếng Anh phải nạp trước GuideCut và các cảnh.
// npx remotion render src/index-product-en.ts Product169 ../video/<tên>.mp4
import './tempo100';
import './lang-en';
import { registerRoot } from 'remotion';
import { ProductRoot } from './ProductRoot';

registerRoot(ProductRoot);
