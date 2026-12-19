-- migration7_roles.sql
-- 三级角色体系：站长(owner) > 管理员(admin) > 编辑者(editor)
-- 权限：站长=全部（含白名单/成员角色）；管理员=仅次于站长（不能增减白名单、不能改成员角色）；
--       编辑者=发帖、自己话题设为仅查看、编辑自己创建/被指派的卷；三级都能发布。
-- 用法：Supabase 控制台 → SQL Editor → 整段粘贴 → 运行前把「你的邮箱@qq.com」改成你自己的邮箱

-- 0. ⬇️ 站长的邮箱（全脚本只改这一处）
do $mig$ declare owner_email text := '你的邮箱@qq.com'; begin

-- 1. profiles 加 role 列，旧 is_admin=true 映射为 admin
alter table public.profiles add column if not exists role text not null default 'editor';
alter table public.profiles add column if not exists email text;
update public.profiles p set email = lower((select u.email from auth.users u where u.id = p.id))
  where email is null;
update public.profiles set role='admin' where is_admin and role='editor';

-- 自动补 email（新用户首次登录创建 profiles 行时）
drop trigger if exists profiles_fill_email on public.profiles;
create or replace function public.fill_profile_email() returns trigger
language plpgsql security definer set search_path=public as $fn$
begin
  if new.email is null or new.email = '' then
    select lower(u.email) into new.email from auth.users u where u.id = new.id;
  end if;
  return new;
end $fn$;
create trigger profiles_fill_email before insert or update on public.profiles
  for each row execute function public.fill_profile_email();

-- 2. 角色帮助函数（security definer 防递归）
create or replace function public.my_role() returns text
language sql stable security definer set search_path=public as $fn$
  select coalesce((select role from public.profiles where id = auth.uid()), '');
$fn$;

create or replace function public.is_mod() returns boolean
language sql stable security definer set search_path=public as $fn$
  select public.my_role() in ('owner','admin');
$fn$;

create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path=public as $fn$
  select public.my_role() = 'owner';
$fn$;

-- 3. 防止普通成员自己改角色（profiles 更新策略是本人可改，需要触发器拦住 role 字段）
create or replace function public.guard_role_change() returns trigger
language plpgsql security definer set search_path=public as $fn$
begin
  if new.role is distinct from old.role and public.my_role() <> 'owner' then
    raise exception '仅站长可以更改成员角色';
  end if;
  return new;
end $fn$;
drop trigger if exists profiles_guard_role on public.profiles;
create trigger profiles_guard_role before update on public.profiles
  for each row execute function public.guard_role_change();

-- 4. 站长设置成员角色的 RPC（前端调用 sb.rpc('set_member_role', ...)）
create or replace function public.set_member_role(target_email text, new_role text)
returns void language plpgsql security definer set search_path=public as $fn$
begin
  if public.my_role() <> 'owner' then raise exception '仅站长可以更改成员角色'; end if;
  if new_role not in ('owner','admin','editor') then raise exception '无效角色'; end if;
  update public.profiles p set role = new_role
    where p.id = (select u.id from auth.users u where lower(u.email) = lower(target_email));
  if not found then raise exception '该邮箱还没有登录过，等 ta 登录一次后再设置角色'; end if;
end $fn$;
grant execute on function public.set_member_role(text,text) to authenticated;

-- 5. 发布权限：白名单内三级都能发布
drop policy if exists "site_data write" on public.site_data;
create policy "site_data write" on public.site_data for all to authenticated
  using (public.is_whitelisted())
  with check (public.is_whitelisted());

-- 6. 白名单增删：仅站长
drop policy if exists "allowed manage" on public.allowed_emails;
create policy "allowed manage" on public.allowed_emails for all to authenticated
  using (public.is_owner())
  with check (public.is_owner());

-- 7. 讨论区：置顶/仅查看/删除他人 → 管理员级（is_mod）；删自己的 → 作者本人
drop policy if exists "posts delete" on public.posts;
create policy "posts delete" on public.posts for delete to authenticated
  using (auth.uid() = user_id or public.is_mod());

drop policy if exists "threads delete" on public.threads;
create policy "threads delete" on public.threads for delete to authenticated
  using (auth.uid() = user_id or public.is_mod());

-- 8. 仅查看的服务端强制：锁定话题里，管理员级或话题作者本人仍可回复
drop policy if exists "posts insert" on public.posts;
create policy "posts insert" on public.posts for insert to authenticated
  with check (
    auth.uid() = user_id
    and public.is_whitelisted()
    and (
      not coalesce((select t.view_only from public.threads t where t.id = thread_id), false)
      or public.is_mod()
      or exists (select 1 from public.threads t where t.id = thread_id and t.user_id = auth.uid())
    )
  );

-- 9. ⬇️ 把你自己设为站长（用上面第 0 段的邮箱）
--    注意：临时禁用防提权触发器——因为此刻站长还不存在，没有权限来源
alter table public.profiles disable trigger profiles_guard_role;
update public.profiles set role='owner'
  where id = (select id from auth.users where lower(email) = lower(owner_email));
alter table public.profiles enable trigger profiles_guard_role;

end $mig$;
