import { DurableObject } from "cloudflare:workers";

/** Hạn mức tải file toàn server mỗi ngày (UTC): một object duy nhất ("global") đếm byte đã cấp vé. */
export class Quota extends DurableObject {
  /** Giữ chỗ `bytes` trong hạn mức `limit` của hôm nay. Trả false nếu vượt. */
  async reserve(bytes: number, limit: number): Promise<boolean> {
    const day = new Date().toISOString().slice(0, 10);
    const used = (await this.ctx.storage.get<number>(`day:${day}`)) ?? 0;
    if (used + bytes > limit) return false;
    await this.ctx.storage.put(`day:${day}`, used + bytes);
    const old = [...(await this.ctx.storage.list({ prefix: "day:" })).keys()].filter((k) => k !== `day:${day}`);
    if (old.length) await this.ctx.storage.delete(old);
    return true;
  }
}
