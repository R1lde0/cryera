-- migration8_public_read.sql
-- 公开浏览：任何人拿到链接就能看全部内容；登录+白名单只控制编辑权限
-- 配合前端「移除锁屏/访客可看讨论区」改造使用

-- 1. 内容公开可读（原来仅白名单内可读）
drop policy if exists "site_data read" on public.site_data;
create policy "site_data read" on public.site_data for select to authenticated using (true);
create policy "site_data read anon" on public.site_data for select to anon using (true);

drop policy if exists "threads read" on public.threads;
create policy "threads read" on public.threads for select to authenticated using (true);
create policy "threads read anon" on public.threads for select to anon using (true);

drop policy if exists "posts read" on public.posts;
create policy "posts read" on public.posts for select to authenticated using (true);
create policy "posts read anon" on public.posts for select to anon using (true);

drop policy if exists "comments read" on public.comments;
create policy "comments read" on public.comments for select to authenticated using (true);
create policy "comments read anon" on public.comments for select to anon using (true);

drop policy if exists "channels read" on public.channels;
create policy "channels read" on public.channels for select to authenticated using (true);
create policy "channels read anon" on public.channels for select to anon using (true);

drop policy if exists "messages read" on public.messages;
create policy "messages read" on public.messages for select to authenticated using (true);
create policy "messages read anon" on public.messages for select to anon using (true);

-- 2. 表级授权：anon 的 SELECT 曾被收走（RLS 策略建了也没用，REST 直接 401 permission denied）
--    ⚠️ 每张表单独一条 GRANT：批量授权中若有一张表异常会导致整条失败
grant select on public.site_data to anon, authenticated;
grant select on public.threads to anon, authenticated;
grant select on public.posts to anon, authenticated;
grant select on public.comments to anon, authenticated;
grant select on public.channels to anon, authenticated;
grant select on public.messages to anon, authenticated;
grant insert, update, delete on public.threads to authenticated;
grant insert, update, delete on public.posts to authenticated;
grant insert, update, delete on public.comments to authenticated;
grant insert, update, delete on public.site_data to authenticated;

-- 3. profiles 仍仅白名单内可读（含邮箱，不公开）；allowed_emails 读写权限不变（仅站长可改）
--    保持 migration4/migration7 的策略即可，无需改动。

-- 4. 写入权限全部不变：发帖/评论仍需登录且在白名单内（前端访客本来就没有入口，这里双重保险）
