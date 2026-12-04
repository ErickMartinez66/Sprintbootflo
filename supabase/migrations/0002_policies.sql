create or replace function public.is_admin()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
    select coalesce(auth.jwt() -> 'app_metadata' ->> 'role', '') = 'admin';
$$;

do $$
declare
    t text;
begin
    for t in select unnest(array[
        'cliente',
        'pedido',
        'costo_c',
        'pedido_accesorio',
        'arreglo',
        'arreglo_accesorio',
        'accesorio',
        'color_flor',
        'viaje',
        'producto',
        'mes',
        'inversion_total'
    ]) loop
        execute format('alter table public.%I enable row level security', t);
        execute format('revoke all on table public.%I from public, anon, authenticated', t);
        execute format('drop policy if exists %I on public.%I', 'admin_' || t || '_all', t);
        execute format(
            'create policy %I on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())',
            'admin_' || t || '_all',
            t
        );
        execute format('grant select, insert, update, delete on table public.%I to authenticated', t);
    end loop;
end $$;

revoke all on all sequences in schema public from public, anon, authenticated;
grant usage on schema public to anon, authenticated;
grant usage, select on all sequences in schema public to authenticated;

drop policy if exists accesorio_public_select on public.accesorio;
create policy accesorio_public_select on public.accesorio
    for select to anon, authenticated
    using (true);

drop policy if exists arreglo_public_select on public.arreglo;
create policy arreglo_public_select on public.arreglo
    for select to anon, authenticated
    using (activo is true);

drop policy if exists color_flor_public_select on public.color_flor;
create policy color_flor_public_select on public.color_flor
    for select to anon, authenticated
    using (activo is true);

grant select on table public.accesorio, public.arreglo, public.color_flor to anon, authenticated;
revoke all on function public.is_admin() from public, anon, authenticated;
grant execute on function public.is_admin() to authenticated;
