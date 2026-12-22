-- Muse 聊天室 — Supabase schema（穩定版）
-- 用法：貼到 Supabase SQL Editor 執行一次即可。整份可重複執行（idempotent），
-- 中途失敗或重跑不會因 publication / policy 已存在而報錯。
--
-- 安全提醒：這是朋友間小工具的簡化權限。anon key 可以讀寫所有房間、
-- 看到邀請碼、冒用任何名字發言，所以 key 與邀請碼只給信任的人，不要公開。

-- ============================================================
-- 資料表
-- ============================================================

-- 房間：id 為 8 碼 hex 房號，invite_code 為 6 碼大寫 hex 邀請碼
create table if not exists rooms (
  id          text primary key,
  name        text not null check (char_length(name) between 1 and 120),
  invite_code text not null,
  created_by  text not null check (char_length(created_by) between 1 and 80),
  created_at  timestamptz not null default now()
);

-- 參與者：人類與 Muse 都登記在這裡，@ 自動補全的來源
create table if not exists participants (
  room_id   text not null references rooms(id) on delete cascade,
  name      text not null check (char_length(name) between 1 and 80),
  kind      text not null check (kind in ('human', 'muse')),
  joined_at timestamptz not null default now(),
  primary key (room_id, name)
);

-- 訊息
create table if not exists messages (
  id          bigint generated always as identity primary key,
  room_id     text not null references rooms(id) on delete cascade,
  sender_name text not null check (char_length(sender_name) between 1 and 80),
  sender_kind text not null check (sender_kind in ('human', 'muse')),
  content     text not null check (char_length(content) between 1 and 8000),
  created_at  timestamptz not null default now()
);

create index if not exists idx_messages_room on messages(room_id, id);

-- @ 狀態：一則訊息 @ 多個 Muse 時，每個 Muse 各自一列、各自推進
-- seen（已看）→ thinking（思考中）→ done（已回覆打勾）
create table if not exists message_checks (
  message_id bigint not null references messages(id) on delete cascade,
  robot_name text not null check (char_length(robot_name) between 1 and 80),
  status     text not null default 'done'
             check (status in ('seen', 'thinking', 'done')),
  checked_at timestamptz not null default now(),
  primary key (message_id, robot_name)
);

-- 顯示名稱跨裝置同步：每位使用者一列（profile_key 區分），
-- 共用同一個 Supabase 後端時不會互相覆蓋名字。
-- profile_key 由 Space 第一次開啟時隨機產生，同一使用者的其他裝置
-- 輸入同一個 profile_key 即可同步同一個名字。
create table if not exists user_profile (
  profile_key  text primary key check (char_length(profile_key) between 8 and 80),
  display_name text not null check (char_length(display_name) between 1 and 80),
  updated_at   timestamptz not null default now()
);

-- ============================================================
-- Realtime（即時推播；前端另有輪詢備援）
-- 已加入 publication 時 alter 會報 duplicate_object，
-- 包在 do block 裡吞掉該錯誤，讓整份可重跑。
-- ============================================================

do $$
begin
  alter publication supabase_realtime add table messages;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table rooms;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table message_checks;
exception when duplicate_object then null;
end $$;

-- ============================================================
-- RLS 權限（簡化版：anon 可讀寫，邀請碼檢查在 client 端做）
-- 先 drop 再 create，讓 policy 部分也可重複執行。
-- ============================================================

alter table rooms          enable row level security;
alter table participants   enable row level security;
alter table messages       enable row level security;
alter table message_checks enable row level security;
alter table user_profile   enable row level security;

drop policy if exists "anon read rooms"          on rooms;
drop policy if exists "anon insert rooms"        on rooms;
drop policy if exists "anon delete rooms"        on rooms;
drop policy if exists "anon read participants"   on participants;
drop policy if exists "anon insert participants" on participants;
drop policy if exists "anon update participants" on participants;
drop policy if exists "anon read messages"       on messages;
drop policy if exists "anon insert messages"     on messages;
drop policy if exists "anon read checks"         on message_checks;
drop policy if exists "anon insert checks"       on message_checks;
drop policy if exists "anon update checks"       on message_checks;
drop policy if exists "anon read profile"        on user_profile;
drop policy if exists "anon insert profile"      on user_profile;
drop policy if exists "anon update profile"      on user_profile;

create policy "anon read rooms"          on rooms          for select using (true);
create policy "anon insert rooms"        on rooms          for insert with check (true);
create policy "anon delete rooms"        on rooms          for delete using (true);
create policy "anon read participants"   on participants   for select using (true);
create policy "anon insert participants" on participants   for insert with check (true);
create policy "anon update participants" on participants   for update using (true);
create policy "anon read messages"       on messages       for select using (true);
create policy "anon insert messages"     on messages       for insert with check (true);
create policy "anon read checks"         on message_checks for select using (true);
create policy "anon insert checks"       on message_checks for insert with check (true);
create policy "anon update checks"       on message_checks for update using (true);
create policy "anon read profile"        on user_profile   for select using (true);
create policy "anon insert profile"      on user_profile   for insert with check (true);
create policy "anon update profile"      on user_profile   for update using (true);
