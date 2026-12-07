-- Một dòng cho mỗi máy mỗi ngày (UTC). Máy gửi lại trong ngày thì ghi đè dòng đó.
CREATE TABLE IF NOT EXISTS pings (
  day      TEXT    NOT NULL,  -- ngày nhận (UTC), YYYY-MM-DD
  install  TEXT    NOT NULL,  -- mã cài đặt ngẫu nhiên do app tạo, không gắn với người hay máy
  first    TEXT    NOT NULL,  -- ngày cài (theo app), dùng tính giữ chân
  ver      TEXT    NOT NULL,
  os       TEXT    NOT NULL,
  arch     TEXT    NOT NULL,
  lang     TEXT    NOT NULL,
  theme    TEXT    NOT NULL,
  features TEXT    NOT NULL,  -- JSON: mảng tên tính năng đang bật
  counts   TEXT    NOT NULL,  -- JSON: số lần dùng từng tính năng từ ping trước
  crashes  INTEGER NOT NULL,  -- số lần crash (macOS ghi file .ips) từ ping trước
  unclean  INTEGER NOT NULL,  -- số lần app không thoát bình thường (crash, Force Quit, mất điện)
  PRIMARY KEY (day, install)
);
CREATE INDEX IF NOT EXISTS pings_install ON pings (install, day);
