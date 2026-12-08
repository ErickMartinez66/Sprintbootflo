alter table public.pedido_accesorio
    add column if not exists cantidad integer;

update public.pedido_accesorio
set cantidad = 1
where cantidad is null or cantidad < 1;

alter table public.pedido_accesorio
    alter column cantidad set default 1;

alter table public.pedido_accesorio
    alter column cantidad set not null;

alter table public.pedido_accesorio
    drop constraint if exists pedido_accesorio_cantidad_check;

alter table public.pedido_accesorio
    add constraint pedido_accesorio_cantidad_check check (cantidad > 0);

create or replace function public._accesorio_es_por_flor(p_nombre text)
returns boolean
language sql
immutable
set search_path = ''
as $$
    select public._normalizar(p_nombre) in (
        'perlitas de rocio',
        'perla en centro de flor'
    );
$$;

create or replace function public._cantidad_accesorio(
    p_nombre text,
    p_cantidad_solicitada integer,
    p_cantidad_flores integer
)
returns integer
language plpgsql
stable
set search_path = ''
as $$
declare
    v_flores integer := greatest(coalesce(p_cantidad_flores, 1), 1);
    v_cantidad integer := coalesce(p_cantidad_solicitada, 1);
begin
    if public._accesorio_es_por_flor(p_nombre) then
        return v_flores;
    end if;

    if v_cantidad < 1 then
        raise exception 'Cantidad de accesorio inválida';
    end if;

    return v_cantidad;
end;
$$;

create or replace function public._replace_pedido_accesorios(
    p_pedido_id bigint,
    p_accesorios jsonb,
    p_cantidad_flores integer
)
returns void
language plpgsql
set search_path = ''
as $$
begin
    delete from public.pedido_accesorio pa where pa.pedido_id = p_pedido_id;

    if p_accesorios is not null and jsonb_typeof(p_accesorios) = 'array' then
        with resueltos as (
            select
                r.id,
                ac.nombre,
                coalesce(public._int(x.value -> 'cantidad'), 1) as cantidad_solicitada
            from jsonb_array_elements(p_accesorios) as x(value)
            cross join lateral (select public._resolve_accesorio(x.value) as id) r
            join public.accesorio ac on ac.id = r.id
            where r.id is not null
        ),
        agrupados as (
            select
                r.id,
                r.nombre,
                sum(r.cantidad_solicitada)::integer as cantidad_solicitada
            from resueltos r
            group by r.id, r.nombre
        )
        insert into public.pedido_accesorio (pedido_id, accesorio_id, cantidad)
        select
            p_pedido_id,
            g.id,
            public._cantidad_accesorio(g.nombre, g.cantidad_solicitada, p_cantidad_flores)
        from agrupados g;
    end if;
end;
$$;

create or replace function public._calcular_accesorios(p_accesorios jsonb, p_cantidad_flores integer)
returns numeric(14,2)
language sql
stable
set search_path = ''
as $$
    with resueltos as (
        select
            r.id,
            ac.nombre,
            coalesce(public._int(x.value -> 'cantidad'), 1) as cantidad_solicitada
        from jsonb_array_elements(
            case
                when jsonb_typeof(p_accesorios) = 'array' then p_accesorios
                else '[]'::jsonb
            end
        ) as x(value)
        cross join lateral (select public._resolve_accesorio(x.value) as id) r
        join public.accesorio ac on ac.id = r.id
        where r.id is not null
    ),
    agrupados as (
        select
            r.id,
            r.nombre,
            sum(r.cantidad_solicitada)::integer as cantidad_solicitada
        from resueltos r
        group by r.id, r.nombre
    )
    select coalesce(sum(
        coalesce(ac.precio, 0) * public._cantidad_accesorio(g.nombre, g.cantidad_solicitada, p_cantidad_flores)
    ), 0)
    from agrupados g
    join public.accesorio ac on ac.id = g.id;
$$;

create or replace function public._calcular_accesorios_pedido(p_pedido_id bigint, p_cantidad_flores integer)
returns numeric(14,2)
language sql
stable
set search_path = ''
as $$
    select coalesce(sum(
        coalesce(a.precio, 0) * public._cantidad_accesorio(a.nombre, pa.cantidad, p_cantidad_flores)
    ), 0)
    from public.pedido_accesorio pa
    join public.accesorio a on a.id = pa.accesorio_id
    where pa.pedido_id = p_pedido_id;
$$;

create or replace function public._calcular_precio_venta(p_arreglo_id bigint, p_cantidad integer, p_accesorios jsonb)
returns numeric(14,2)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
    v_precio_base numeric(14,2);
    v_flores_base integer;
    v_accesorios numeric(14,2);
begin
    select a.precio_venta, a.cantidad_flores
    into v_precio_base, v_flores_base
    from public.arreglo a
    where a.id = p_arreglo_id and a.activo is true;

    if not found or coalesce(v_flores_base, 0) <= 0 then
        raise exception 'Invalid arreglo';
    end if;

    v_accesorios := public._calcular_accesorios(p_accesorios, p_cantidad);

    return round(
        v_precio_base / v_flores_base * coalesce(p_cantidad, 0) + v_accesorios,
        0
    );
end;
$$;

create or replace function public._pedido_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', p.id,
        'precioVenta', coalesce(p.precio_venta, 0),
        'precioInversion', coalesce(p.precio_inversion, 0),
        'precioGanancia', coalesce(p.precio_ganancia, 0),
        'cantidadFlores', coalesce(p.cantidad_flores, 0),
        'colores', coalesce(p.colores, '[]'::jsonb),
        'fechaEntrega', to_char(p.fecha_entrega, 'YYYY-MM-DD'),
        'estado', p.estado,
        'inversionFijaAplicada', coalesce(p.inversion_fija_aplicada, false),
        'clienteId', p.cliente_id,
        'cliente', case
            when c.id is null then null::jsonb
            else jsonb_build_object(
                'id', c.id,
                'nombre', c.nombre,
                'direccion', c.direccion,
                'numero', c.numero
            )
        end,
        'costoC', case
            when cc.id is null then null::jsonb
            else jsonb_build_object(
                'id', cc.id,
                'pedidoId', cc.pedido_id,
                'palos', coalesce(cc.palos, 0),
                'petalos', coalesce(cc.petalos, 0),
                'hoja', coalesce(cc.hoja, 0),
                'hojam', coalesce(cc.hojam, 0),
                'lazo', coalesce(cc.lazo, 0),
                'mariposa', coalesce(cc.mariposa, 0),
                'cilicona', coalesce(cc.cilicona, 0),
                'otro', coalesce(cc.otro, 0)
            )
        end,
        'accesorios', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', a.id,
                'nombre', a.nombre,
                'precio', coalesce(a.precio, 0),
                'cantidad', coalesce(pa.cantidad, 1),
                'subtotal', coalesce(a.precio, 0) * coalesce(pa.cantidad, 1)
            ) order by a.nombre, a.id)
            from public.pedido_accesorio pa
            join public.accesorio a on a.id = pa.accesorio_id
            where pa.pedido_id = p.id
        ), '[]'::jsonb)
    )
    from public.pedido p
    left join public.cliente c on c.id = p.cliente_id
    left join public.costo_c cc on cc.pedido_id = p.id
    where p.id = p_id;
$$;

create or replace function public.crear_pedido(p_pedido jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
    v_cantidad integer;
    v_arreglo_id bigint;
    v_arreglo_id_texto text;
    v_precio_venta numeric(14,2);
    v_precio_inversion numeric(14,2);
    v_precio_ganancia numeric(14,2);
    v_fecha date;
    v_colores jsonb;
    v_cliente_id bigint;
    v_costo jsonb;
begin
    if p_pedido is null or jsonb_typeof(p_pedido) <> 'object' then
        raise exception 'Invalid pedido';
    end if;

    v_cantidad := public._int(p_pedido -> 'cantidadFlores');
    v_arreglo_id_texto := public._text(p_pedido -> 'arregloId');

    if v_arreglo_id_texto ~ '^[0-9]+$' then
        v_arreglo_id := v_arreglo_id_texto::bigint;
    end if;

    if v_arreglo_id is not null and exists (
        select 1
        from public.arreglo a
        where a.id = v_arreglo_id and a.activo is true
    ) then
        v_precio_venta := public._calcular_precio_venta(
            v_arreglo_id,
            v_cantidad,
            p_pedido -> 'accesorios'
        );
    else
        v_precio_venta := coalesce(public._num(p_pedido -> 'precioVenta'), 0);
    end if;
    v_colores := public._validar_colores(p_pedido -> 'colores', v_cantidad);
    v_fecha := public._date(p_pedido -> 'fechaEntrega');
    v_precio_inversion := coalesce(v_cantidad, 0)::numeric * 250;
    v_precio_ganancia := coalesce(v_precio_venta, 0) - coalesce(v_precio_inversion, 0);
    v_cliente_id := public._crear_cliente_publico(p_pedido -> 'cliente');

    insert into public.pedido (
        precio_venta,
        precio_inversion,
        precio_ganancia,
        cantidad_flores,
        colores,
        fecha_entrega,
        estado,
        inversion_fija_aplicada,
        cliente_id
    )
    values (
        v_precio_venta,
        v_precio_inversion,
        v_precio_ganancia,
        v_cantidad,
        v_colores,
        v_fecha,
        'pendiente',
        false,
        v_cliente_id
    )
    returning id into v_id;

    v_costo := p_pedido -> 'costoC';

    if v_costo is not null and jsonb_typeof(v_costo) = 'object' then
        insert into public.costo_c (
            palos, petalos, hoja, hojam, lazo, mariposa, cilicona, otro, pedido_id
        )
        values (
            coalesce(public._int(v_costo -> 'palos'), 0),
            coalesce(public._int(v_costo -> 'petalos'), 0),
            coalesce(public._int(v_costo -> 'hoja'), 0),
            coalesce(public._int(v_costo -> 'hojam'), public._int(v_costo -> 'hojaM'), 0),
            coalesce(public._int(v_costo -> 'lazo'), 0),
            coalesce(public._int(v_costo -> 'mariposa'), 0),
            coalesce(public._int(v_costo -> 'cilicona'), 0),
            coalesce(public._int(v_costo -> 'otro'), 0),
            v_id
        );
    end if;

    perform public._replace_pedido_accesorios(v_id, p_pedido -> 'accesorios', v_cantidad);

    if v_fecha is not null then
        perform public._sincronizar_mes(extract(year from v_fecha)::integer, extract(month from v_fecha)::integer);
    end if;

    return public._pedido_json(v_id);
end;
$$;

create or replace function public.actualizar_pedido(p_id bigint, p_pedido jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_old_cantidad integer;
    v_old_precio_venta numeric(14,2);
    v_old_inversion numeric(14,2);
    v_old_fecha date;
    v_old_estado text;
    v_old_aplicada boolean;
    v_old_cliente_id bigint;
    v_old_colores jsonb;
    v_old_accesorios numeric(14,2);
    v_new_cantidad integer;
    v_new_precio_venta numeric(14,2);
    v_new_inversion numeric(14,2);
    v_new_ganancia numeric(14,2);
    v_new_fecha date;
    v_new_colores jsonb;
    v_new_cliente_id bigint;
    v_new_accesorios numeric(14,2);
    v_precio_por_flor numeric(14,4);
    v_costo jsonb;
begin
    perform public._require_admin();

    if p_pedido is null or jsonb_typeof(p_pedido) <> 'object' then
        raise exception 'Invalid pedido';
    end if;

    select
        p.cantidad_flores,
        p.precio_venta,
        p.precio_inversion,
        p.fecha_entrega,
        p.estado,
        p.inversion_fija_aplicada,
        p.cliente_id,
        p.colores
    into
        v_old_cantidad,
        v_old_precio_venta,
        v_old_inversion,
        v_old_fecha,
        v_old_estado,
        v_old_aplicada,
        v_old_cliente_id,
        v_old_colores
    from public.pedido p
    where p.id = p_id
    for update;

    if not found then
        raise exception 'Pedido no encontrado';
    end if;

    v_new_cantidad := case
        when p_pedido ? 'cantidadFlores' then coalesce(public._int(p_pedido -> 'cantidadFlores'), v_old_cantidad)
        else v_old_cantidad
    end;
    v_old_accesorios := public._calcular_accesorios_pedido(p_id, v_old_cantidad);

    if (p_pedido ? 'accesorios') or (p_pedido ? 'cantidadFlores') then
        v_new_accesorios := case
            when p_pedido ? 'accesorios' then
                public._calcular_accesorios(p_pedido -> 'accesorios', v_new_cantidad)
            else
                public._calcular_accesorios_pedido(p_id, v_new_cantidad)
        end;
        v_precio_por_flor := case
            when coalesce(v_old_cantidad, 0) > 0 then
                (coalesce(v_old_precio_venta, 0) - coalesce(v_old_accesorios, 0)) / v_old_cantidad
            else
                0
        end;
        v_new_precio_venta := round(
            coalesce(v_precio_por_flor, 0) * coalesce(v_new_cantidad, 0) + coalesce(v_new_accesorios, 0),
            0
        );
    elsif p_pedido ? 'precioVenta' then
        v_new_precio_venta := coalesce(public._num(p_pedido -> 'precioVenta'), 0);
    else
        v_new_precio_venta := coalesce(v_old_precio_venta, 0);
    end if;
    v_new_fecha := case
        when p_pedido ? 'fechaEntrega' then public._date(p_pedido -> 'fechaEntrega')
        else v_old_fecha
    end;
    v_new_colores := case
        when p_pedido ? 'colores' or p_pedido ? 'cantidadFlores'
            then public._validar_colores(coalesce(p_pedido -> 'colores', v_old_colores), v_new_cantidad)
        else v_old_colores
    end;
    v_new_inversion := coalesce(v_new_cantidad, 0)::numeric * 250;
    v_new_ganancia := coalesce(v_new_precio_venta, 0) - coalesce(v_new_inversion, 0);
    v_new_cliente_id := case
        when p_pedido ? 'cliente' then public._resolver_cliente(p_pedido -> 'cliente', v_old_cliente_id)
        else v_old_cliente_id
    end;

    if v_old_estado = 'entregado' and coalesce(v_old_aplicada, false) then
        perform public._ajustar_inversion_fija(coalesce(v_new_inversion, 0) - coalesce(v_old_inversion, 0));
    end if;

    update public.pedido p
    set precio_venta = v_new_precio_venta,
        precio_inversion = v_new_inversion,
        precio_ganancia = v_new_ganancia,
        cantidad_flores = v_new_cantidad,
        colores = v_new_colores,
        fecha_entrega = v_new_fecha,
        cliente_id = v_new_cliente_id
    where p.id = p_id;

    v_costo := p_pedido -> 'costoC';

    if p_pedido ? 'costoC' then
        if v_costo is not null and jsonb_typeof(v_costo) = 'object' then
            insert into public.costo_c (
                palos, petalos, hoja, hojam, lazo, mariposa, cilicona, otro, pedido_id
            )
            values (
                coalesce(public._int(v_costo -> 'palos'), 0),
                coalesce(public._int(v_costo -> 'petalos'), 0),
                coalesce(public._int(v_costo -> 'hoja'), 0),
                coalesce(public._int(v_costo -> 'hojam'), public._int(v_costo -> 'hojaM'), 0),
                coalesce(public._int(v_costo -> 'lazo'), 0),
                coalesce(public._int(v_costo -> 'mariposa'), 0),
                coalesce(public._int(v_costo -> 'cilicona'), 0),
                coalesce(public._int(v_costo -> 'otro'), 0),
                p_id
            )
            on conflict (pedido_id) do update
            set palos = excluded.palos,
                petalos = excluded.petalos,
                hoja = excluded.hoja,
                hojam = excluded.hojam,
                lazo = excluded.lazo,
                mariposa = excluded.mariposa,
                cilicona = excluded.cilicona,
                otro = excluded.otro;
        else
            delete from public.costo_c cc where cc.pedido_id = p_id;
        end if;
    end if;

    if p_pedido ? 'accesorios' then
        perform public._replace_pedido_accesorios(p_id, p_pedido -> 'accesorios', v_new_cantidad);
    elsif p_pedido ? 'cantidadFlores' then
        update public.pedido_accesorio pa
        set cantidad = public._cantidad_accesorio(a.nombre, pa.cantidad, v_new_cantidad)
        from public.accesorio a
        where a.id = pa.accesorio_id
          and pa.pedido_id = p_id
          and public._accesorio_es_por_flor(a.nombre);
    end if;

    if v_old_fecha is not null then
        perform public._sincronizar_mes(extract(year from v_old_fecha)::integer, extract(month from v_old_fecha)::integer);
    end if;

    if v_new_fecha is not null and v_new_fecha is distinct from v_old_fecha then
        perform public._sincronizar_mes(extract(year from v_new_fecha)::integer, extract(month from v_new_fecha)::integer);
    end if;

    return public._pedido_json(p_id);
end;
$$;

create or replace function public._replace_pedido_accesorios(p_pedido_id bigint, p_accesorios jsonb)
returns void
language plpgsql
set search_path = ''
as $$
declare
    v_cantidad_flores integer;
begin
    select p.cantidad_flores
    into v_cantidad_flores
    from public.pedido p
    where p.id = p_pedido_id;

    perform public._replace_pedido_accesorios(p_pedido_id, p_accesorios, v_cantidad_flores);
end;
$$;

revoke all on function public._accesorio_es_por_flor(text) from public, anon, authenticated;
revoke all on function public._cantidad_accesorio(text, integer, integer) from public, anon, authenticated;
revoke all on function public._replace_pedido_accesorios(bigint, jsonb) from public, anon, authenticated;
revoke all on function public._replace_pedido_accesorios(bigint, jsonb, integer) from public, anon, authenticated;
revoke all on function public._calcular_accesorios(jsonb, integer) from public, anon, authenticated;
revoke all on function public._calcular_accesorios_pedido(bigint, integer) from public, anon, authenticated;
