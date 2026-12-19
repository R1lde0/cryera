-- migration6_thread_viewonly.sql
-- 话题级「仅查看」：管理员可把某个话题设为仅查看，其他人只能浏览不能回复
-- 在 Supabase 控制台 → SQL Editor 里整体执行一次

-- 1) threads 表加 view_only 列
alter table public.threads add column if not exists view_only boolean not null default false;

-- 2) 服务端强制：仅查看的话题，非管理员插不进回复（防止绕过前端直接调接口）
drop policy if exists "posts insert" on public.posts;
create policy "posts insert" on public.posts for insert to authenticated
  with check (
    auth.uid() = user_id
    and (
      not coalesce((select t.view_only from public.threads t where t.id = thread_id), false)
      or exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_admin)
    )
  );

-- 3) 话题更新权限检查（确认管理员/作者能切换 view_only 开关）
drop policy if exists "threads update" on public.threads;
create policy "threads update" on public.threads for update to authenticated
  using (
    auth.uid() = user_id
    or exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_admin)
  )
  with check (
    auth.uid() = user_id
    or exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_admin)
  );

-- 4) （可选）现在所有人都是管理员。只保留你自己的管理员身份的话，
--    把下面的邮箱改成你的，其他账号会被降为普通用户：
-- update public.profiles set is_admin = false where id in (
--   select u.id from auth.users u where lower(u.email) <> '你的邮箱@qq.com'
-- );
