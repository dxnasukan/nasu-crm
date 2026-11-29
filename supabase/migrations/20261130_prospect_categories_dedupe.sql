-- =====================================================================
-- 案件種別（prospect_categories）の重複を消し、以後二重に入らないようにする
-- 実行場所：Supabase ダッシュボード → SQL Editor
-- 作成：2026-11-30
--
-- 背景：
--   AK-0068 の案件種別が「薬品・薬品・薬品」と三重に入っていた（2026-11-26 の打合せで指摘）。
--   種別の保存は「その案件の種別を消す → 選んだ種別を入れる」の順。
--   消す処理が行単位の権限（RLS）で許されていないと、エラーにならず 0 件削除になり、
--   保存するたびに同じ種別が1行ずつ増える。画面側は 2026-11-30 の修正で二重に入れないようにした。
--
-- 内容：
--   0. 確認（重複の件数と、削除の権限）
--   1. 重複している行を1行だけ残して消す
--   2. 同じ案件に同じ種別を二重に入れられないようにする（unique 制約）
--   2-2. 種別の削除をログインしている人全員に許す（案件の編集権限とそろえる）
--
-- 確認結果（2026-11-30）：重複は9件（AK-0040, 42, 43, 46, 48, 49, 68, 69, 70。最大8行）
-- 適用（2026-11-30）：1〜2-2 を実行し成功。3. の確認で重複の残り 0、削除の許可 1
--
-- 影響：
-- ・案件種別の中身は変わらない（同じ値の重複が消えるだけ）
-- ・画面の修正より先に実行しても後に実行しても、保存は壊れない
--   （画面が古いままでも、二重に入れようとした分が入らなくなるだけ）
-- ・SQL Editor は全体を1つの処理として実行するので、途中でエラーになれば全部取り消される
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. 確認（先にこれだけ実行して、結果を貼ってください）
-- ---------------------------------------------------------------------
-- 0-1. 重複している案件と種別
-- select p.prospect_no, p.title, c.category, count(*) as 行数
-- from public.prospect_categories c
-- join public.prospects p on p.id = c.prospect_id
-- group by p.prospect_no, p.title, c.category
-- having count(*) > 1
-- order by p.prospect_no;
--
-- 0-2. 案件種別テーブルの権限（削除＝DELETE が誰に許されているか）
-- select policyname, cmd, roles, qual, with_check
-- from pg_policies
-- where schemaname = 'public' and tablename = 'prospect_categories'
-- order by cmd;


-- ---------------------------------------------------------------------
-- 1. 重複を消す（同じ案件・同じ種別の行を1行だけ残す）
-- ---------------------------------------------------------------------
delete from public.prospect_categories a
using public.prospect_categories b
where a.prospect_id = b.prospect_id
  and a.category = b.category
  and a.ctid > b.ctid;

-- ---------------------------------------------------------------------
-- 2. 以後、同じ案件に同じ種別を二重に入れられないようにする
-- ---------------------------------------------------------------------
alter table public.prospect_categories
  drop constraint if exists prospect_categories_prospect_id_category_key,
  add constraint prospect_categories_prospect_id_category_key unique (prospect_id, category);

-- ---------------------------------------------------------------------
-- 2-2. 種別の削除を、案件を編集できる人（ログインしている人）全員に許す
--      2026-11-30 の確認：
--        prospects の UPDATE はログインしている人なら誰でも可。
--        prospect_categories の INSERT も誰でも可なのに、DELETE だけ「管理者・案件担当」に限られていた。
--        → 担当者以外が種別を変えると、古い種別が消えずに残っていた。
--      既存の「DELETE：本人または管理者」「本人または管理者が編集可」は残したまま、許可を1つ足す
--      （許可は「どれか1つに当てはまればよい」ので、足すだけで広がる）
-- ---------------------------------------------------------------------
drop policy if exists "DELETE：認証済みユーザー" on public.prospect_categories;
create policy "DELETE：認証済みユーザー" on public.prospect_categories
  for delete
  using (auth.role() = 'authenticated');


-- ---------------------------------------------------------------------
-- 3. 確認（変更のあとに実行する。0 件なら成功）
-- ---------------------------------------------------------------------
-- select count(*) from (
--   select prospect_id, category from public.prospect_categories
--   group by prospect_id, category having count(*) > 1
-- ) d;


-- ---------------------------------------------------------------------
-- 4. 元に戻すとき（通常は実行しない）
--    消した重複は戻せないが、中身は同じ値なので戻す必要はない
-- ---------------------------------------------------------------------
-- alter table public.prospect_categories drop constraint if exists prospect_categories_prospect_id_category_key;
-- drop policy if exists "DELETE：認証済みユーザー" on public.prospect_categories;
