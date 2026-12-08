create or replace function public._text(p_value jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
    select case
        when p_value is null or jsonb_typeof(p_value) = 'null' then null
        else nullif(btrim(p_value #>> '{}'), '')
    end;
$$;

create or replace function public._num(p_value jsonb)
returns numeric
language sql
immutable
set search_path = ''
as $$
    select case
        when p_value is null or jsonb_typeof(p_value) = 'null' then null
        else btrim(p_value #>> '{}')::numeric
    end;
$$;

create or replace function public._int(p_value jsonb)
returns integer
language sql
immutable
set search_path = ''
as $$
    select public._num(p_value)::integer;
$$;

create or replace function public._bool(p_value jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
    select case
        when p_value is null or jsonb_typeof(p_value) = 'null' then null
        when jsonb_typeof(p_value) = 'boolean' then (p_value #>> '{}')::boolean
        when jsonb_typeof(p_value) = 'string' then lower(btrim(p_value #>> '{}')) in ('true', 't', '1', 'si', 'sí', 'yes', 'y', 'on')
        else null
    end;
$$;

create or replace function public._date(p_value jsonb)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
    v_value text := public._text(p_value);
begin
    v_value := nullif(btrim(v_value), '');
    if v_value is null then
        return null;
    end if;
    if v_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
        raise exception 'Invalid date: %', v_value;
    end if;
    return v_value::date;
exception
    when others then
        raise exception 'Invalid date: %', v_value;
end;
$$;

create or replace function public._normalizar(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
    select btrim(regexp_replace(
        regexp_replace(translate(lower(btrim(coalesce(p_value, ''))), 'áéíóúñü', 'aeiounu'), '[^a-z0-9]+', ' ', 'g'),
        ' +', ' ', 'g'
    ));
$$;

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

create or replace function public._slug(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
    select case
        when btrim(regexp_replace(translate(lower(btrim(coalesce(p_value, ''))), 'áéíóúñü', 'aeiounu'), '[^a-z0-9]+', '-', 'g'), '-') = ''
            then 'color'
        else btrim(regexp_replace(translate(lower(btrim(coalesce(p_value, ''))), 'áéíóúñü', 'aeiounu'), '[^a-z0-9]+', '-', 'g'), '-')
    end;
$$;

create or replace function public._require_admin()
returns void
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
    if not public.is_admin() then
        raise exception 'Forbidden' using errcode = '42501';
    end if;
end;
$$;

create or replace function public._accesorio_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', a.id,
        'nombre', a.nombre,
        'precio', coalesce(a.precio, 0)
    )
    from public.accesorio a
    where a.id = p_id;
$$;

create or replace function public._color_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', c.id,
        'valor', c.valor,
        'nombre', c.nombre,
        'hex', c.hex,
        'activo', coalesce(c.activo, false),
        'orden', coalesce(c.orden, 0)
    )
    from public.color_flor c
    where c.id = p_id;
$$;

create or replace function public._arreglo_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', a.id,
        'nombre', a.nombre,
        'descripcion', a.descripcion,
        'precioVenta', coalesce(a.precio_venta, 0),
        'cantidadFlores', coalesce(a.cantidad_flores, 0),
        'colorFlores', a.color_flores,
        'emoji', a.emoji,
        'gradiente', a.gradiente,
        'imagenUrl', a.imagen_url,
        'activo', coalesce(a.activo, false),
        'orden', coalesce(a.orden, 0),
        'accesorios', coalesce((
            select jsonb_agg(public._accesorio_json(ac.id) order by ac.nombre, ac.id)
            from public.arreglo_accesorio aa
            join public.accesorio ac on ac.id = aa.accesorio_id
            where aa.arreglo_id = a.id
        ), '[]'::jsonb)
    )
    from public.arreglo a
    where a.id = p_id;
$$;

create or replace function public._producto_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', pr.id,
        'nombre', pr.nombre,
        'cantidad', coalesce(pr.cantidad, 0),
        'costoPorUnidad', coalesce(pr.costo_por_unidad, 0),
        'viajeId', pr.viaje_id
    )
    from public.producto pr
    where pr.id = p_id;
$$;

create or replace function public._viaje_json(p_id bigint)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', v.id,
        'inversion', coalesce(v.inversion, 0),
        'fechaCreacion', to_char(v.fecha_creacion, 'YYYY-MM-DD'),
        'productos', coalesce((
            select jsonb_agg(public._producto_json(pr.id) order by pr.id)
            from public.producto pr
            where pr.viaje_id = v.id
        ), '[]'::jsonb)
    )
    from public.viaje v
    where v.id = p_id;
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

create or replace function public._mes_json(p_id integer)
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', m.id,
        'mes', m.mes,
        'anio', m.anio,
        'gananciaTotal', coalesce(m.ganancia_total, 0),
        'cantidadPedidos', coalesce(m.cantidad_pedidos, 0)
    )
    from public.mes m
    where m.id = p_id;
$$;

create or replace function public._inversion_json()
returns jsonb
language sql
stable
set search_path = ''
as $$
    select jsonb_build_object(
        'id', coalesce(i.id, 1),
        'inversion', coalesce(i.inversion, 0),
        'inversionDolares', coalesce(i.inversion_dolares, 0),
        'inversionFija', coalesce(i.inversion_fija, 0)
    )
    from (select 1 as id) s
    left join public.inversion_total i on i.id = s.id;
$$;

create or replace function public._ajustar_inversion_fija(p_delta numeric)
returns void
language plpgsql
set search_path = ''
as $$
declare
    v_id bigint;
begin
    insert into public.inversion_total (id, inversion, inversion_dolares, inversion_fija)
    values (1, 0, 0, 0)
    on conflict (id) do nothing;

    select it.id into v_id
    from public.inversion_total it
    where it.id = 1
    for update;

    update public.inversion_total it
    set inversion_fija = coalesce(it.inversion_fija, 0) + coalesce(p_delta, 0)
    where it.id = 1;
end;
$$;

create or replace function public._sincronizar_mes(p_anio integer, p_mes integer)
returns void
language plpgsql
set search_path = ''
as $$
declare
    v_id integer;
    v_desde date;
    v_hasta date;
    v_cantidad bigint;
    v_ganancia numeric;
begin
    if p_anio is null or p_mes is null or p_anio < 1 or p_anio > 9999 or p_mes < 1 or p_mes > 12 then
        raise exception 'Invalid mes';
    end if;

    v_id := p_anio * 100 + p_mes;
    v_desde := make_date(p_anio, p_mes, 1);
    v_hasta := (v_desde + interval '1 month')::date;

    delete from public.mes m
    where m.anio = p_anio and m.mes = p_mes and m.id <> v_id;

    select count(p.id), coalesce(sum(case when p.estado = 'entregado' then p.precio_ganancia else null end), 0)
    into v_cantidad, v_ganancia
    from public.pedido p
    where p.fecha_entrega >= v_desde and p.fecha_entrega < v_hasta;

    if coalesce(v_cantidad, 0) = 0 then
        delete from public.mes m where m.id = v_id;
        return;
    end if;

    insert into public.mes (id, mes, anio, ganancia_total, cantidad_pedidos)
    values (v_id, p_mes, p_anio, coalesce(v_ganancia, 0), v_cantidad::integer)
    on conflict (id) do update
    set mes = excluded.mes,
        anio = excluded.anio,
        ganancia_total = excluded.ganancia_total,
        cantidad_pedidos = excluded.cantidad_pedidos;
end;
$$;

create or replace function public._validar_colores(p_colores jsonb, p_cantidad_flores integer)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
    v_resultado jsonb := '[]'::jsonb;
    v_vistos text[] := array[]::text[];
    v_item jsonb;
    v_color text;
    v_cantidad integer;
    v_total integer := 0;
begin
    if p_cantidad_flores is null or p_cantidad_flores < 1 then
        raise exception 'Cantidad de flores inválida';
    end if;

    if p_colores is null or jsonb_typeof(p_colores) <> 'array' or jsonb_array_length(p_colores) = 0 then
        raise exception 'Debe indicar al menos un color';
    end if;

    for v_item in select value from jsonb_array_elements(p_colores) loop
        v_color := public._text(v_item -> 'color');
        v_cantidad := public._int(v_item -> 'cantidad');

        if v_color is null or v_cantidad is null or v_cantidad < 1 then
            raise exception 'Color inválido';
        end if;

        if lower(v_color) = any(v_vistos) then
            raise exception 'Colores duplicados';
        end if;

        v_vistos := array_append(v_vistos, lower(v_color));
        v_total := v_total + v_cantidad;
        v_resultado := v_resultado || jsonb_build_object('cantidad', v_cantidad, 'color', v_color);
    end loop;

    if v_total <> p_cantidad_flores then
        raise exception 'La suma de colores debe igualar la cantidad de flores';
    end if;

    return v_resultado;
end;
$$;

create or replace function public._resolver_cliente(p_cliente jsonb, p_default bigint)
returns bigint
language plpgsql
set search_path = ''
as $$
declare
    v_id bigint;
    v_nombre text;
    v_numero text;
    v_direccion text;
begin
    if p_cliente is null or jsonb_typeof(p_cliente) <> 'object' then
        return p_default;
    end if;

    v_id := nullif(public._int(p_cliente -> 'id'), 0)::bigint;

    if v_id is not null and exists (select 1 from public.cliente c where c.id = v_id) then
        return v_id;
    end if;

    v_nombre := public._text(p_cliente -> 'nombre');
    v_numero := public._text(p_cliente -> 'numero');
    v_direccion := public._text(p_cliente -> 'direccion');
    v_id := null;

    if v_nombre is not null or v_numero is not null then
        select c.id into v_id
        from public.cliente c
        where (v_nombre is null or btrim(c.nombre) = v_nombre)
          and (v_numero is null or btrim(c.numero) = v_numero)
        order by c.id
        limit 1;
    end if;

    if v_id is not null then
        return v_id;
    end if;

    insert into public.cliente (direccion, nombre, numero)
    values (v_direccion, v_nombre, v_numero)
    returning id into v_id;

    return v_id;
end;
$$;

create or replace function public._crear_cliente_publico(p_cliente jsonb)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
    v_nombre text;
    v_numero text;
    v_direccion text;
begin
    if p_cliente is null or jsonb_typeof(p_cliente) <> 'object' then
        return null;
    end if;

    v_nombre := nullif(btrim(coalesce(p_cliente ->> 'nombre', '')), '');
    v_numero := nullif(btrim(coalesce(p_cliente ->> 'numero', '')), '');
    v_direccion := nullif(btrim(coalesce(p_cliente ->> 'direccion', '')), '');

    if v_nombre is null and v_numero is null and v_direccion is null then
        return null;
    end if;

    insert into public.cliente (direccion, nombre, numero)
    values (v_direccion, v_nombre, v_numero)
    returning id into v_id;

    return v_id;
end;
$$;

create or replace function public._resolve_accesorio(p_item jsonb)
returns bigint
language plpgsql
stable
set search_path = ''
as $$
declare
    v_id bigint;
    v_nombre text;
begin
    v_id := nullif(public._int(p_item -> 'id'), 0)::bigint;

    if v_id is not null and exists (select 1 from public.accesorio a where a.id = v_id) then
        return v_id;
    end if;

    v_nombre := public._text(p_item -> 'nombre');

    if v_nombre is null then
        return null;
    end if;

    select a.id into v_id
    from public.accesorio a
    where btrim(a.nombre) = v_nombre
    order by a.id
    limit 1;

    if v_id is not null then
        return v_id;
    end if;

    select a.id into v_id
    from public.accesorio a
    where public._normalizar(a.nombre) = public._normalizar(v_nombre)
    order by a.id
    limit 1;

    return v_id;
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

create or replace function public._replace_arreglo_accesorios(p_arreglo_id bigint, p_accesorios jsonb)
returns void
language plpgsql
set search_path = ''
as $$
begin
    delete from public.arreglo_accesorio aa where aa.arreglo_id = p_arreglo_id;

    if p_accesorios is not null and jsonb_typeof(p_accesorios) = 'array' then
        insert into public.arreglo_accesorio (arreglo_id, accesorio_id)
        select p_arreglo_id, r.id
        from jsonb_array_elements(p_accesorios) as x(value)
        cross join lateral (select public._resolve_accesorio(x.value) as id) r
        where r.id is not null
        on conflict do nothing;
    end if;
end;
$$;

create or replace function public._replace_productos(p_viaje_id bigint, p_productos jsonb)
returns void
language plpgsql
set search_path = ''
as $$
begin
    delete from public.producto pr where pr.viaje_id = p_viaje_id;

    if p_productos is not null and jsonb_typeof(p_productos) = 'array' then
        insert into public.producto (nombre, cantidad, costo_por_unidad, viaje_id)
        select
            public._text(x.value -> 'nombre'),
            coalesce(public._int(x.value -> 'cantidad'), 0),
            coalesce(public._num(x.value -> 'costoPorUnidad'), public._num(x.value -> 'costo_por_unidad'), 0),
            p_viaje_id
        from jsonb_array_elements(p_productos) as x(value)
        where jsonb_typeof(x.value) = 'object';
    end if;
end;
$$;

create or replace function public.ping()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
    select true;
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
    v_accesorios numeric(14,2) := 0;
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

create or replace function public.actualizar_estado_pedido(p_id bigint, p_estado text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_estado text := lower(btrim(coalesce(p_estado, '')));
    v_old_estado text;
    v_aplicada boolean;
    v_inversion numeric(14,2);
    v_fecha date;
begin
    perform public._require_admin();

    if v_estado not in ('pendiente', 'entregado') then
        raise exception 'Estado inválido';
    end if;

    select p.estado, p.inversion_fija_aplicada, p.precio_inversion, p.fecha_entrega
    into v_old_estado, v_aplicada, v_inversion, v_fecha
    from public.pedido p
    where p.id = p_id
    for update;

    if not found then
        raise exception 'Pedido no encontrado';
    end if;

    if v_old_estado is distinct from v_estado then
        if v_estado = 'entregado' and not coalesce(v_aplicada, false) then
            perform public._ajustar_inversion_fija(coalesce(v_inversion, 0));
            update public.pedido p set inversion_fija_aplicada = true where p.id = p_id;
        elsif v_estado = 'pendiente' and coalesce(v_aplicada, false) then
            perform public._ajustar_inversion_fija(-coalesce(v_inversion, 0));
            update public.pedido p set inversion_fija_aplicada = false where p.id = p_id;
        end if;

        update public.pedido p set estado = v_estado where p.id = p_id;
    elsif v_estado = 'entregado' and not coalesce(v_aplicada, false) then
        perform public._ajustar_inversion_fija(coalesce(v_inversion, 0));
        update public.pedido p set inversion_fija_aplicada = true where p.id = p_id;
    elsif v_estado = 'pendiente' and coalesce(v_aplicada, false) then
        perform public._ajustar_inversion_fija(-coalesce(v_inversion, 0));
        update public.pedido p set inversion_fija_aplicada = false where p.id = p_id;
    end if;

    if v_fecha is not null then
        perform public._sincronizar_mes(extract(year from v_fecha)::integer, extract(month from v_fecha)::integer);
    end if;

    return public._pedido_json(p_id);
end;
$$;

create or replace function public.eliminar_pedido(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_estado text;
    v_aplicada boolean;
    v_inversion numeric(14,2);
    v_fecha date;
begin
    perform public._require_admin();

    select p.estado, p.inversion_fija_aplicada, p.precio_inversion, p.fecha_entrega
    into v_estado, v_aplicada, v_inversion, v_fecha
    from public.pedido p
    where p.id = p_id
    for update;

    if not found then
        raise exception 'Pedido no encontrado';
    end if;

    if v_estado = 'entregado' and coalesce(v_aplicada, false) then
        perform public._ajustar_inversion_fija(-coalesce(v_inversion, 0));
    end if;

    delete from public.pedido_accesorio pa where pa.pedido_id = p_id;
    delete from public.costo_c cc where cc.pedido_id = p_id;
    delete from public.pedido p where p.id = p_id;

    if v_fecha is not null then
        perform public._sincronizar_mes(extract(year from v_fecha)::integer, extract(month from v_fecha)::integer);
    end if;
end;
$$;

create or replace function public.asignar_cliente_pedido(p_id bigint, p_cliente jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_cliente_id bigint;
begin
    perform public._require_admin();

    select p.cliente_id into v_cliente_id
    from public.pedido p
    where p.id = p_id;

    if not found then
        raise exception 'Pedido no encontrado';
    end if;

    v_cliente_id := public._resolver_cliente(p_cliente, v_cliente_id);

    update public.pedido p set cliente_id = v_cliente_id where p.id = p_id;

    return public._pedido_json(p_id);
end;
$$;

create or replace function public.listar_pedidos()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._pedido_json(p.id)
    from public.pedido p
    order by p.id;
end;
$$;

create or replace function public.listar_pedidos_del_mes(p_id integer)
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_anio integer;
    v_mes integer;
    v_desde date;
    v_hasta date;
begin
    perform public._require_admin();

    if p_id is null then
        raise exception 'Invalid mes id';
    end if;

    v_anio := p_id / 100;
    v_mes := p_id % 100;

    if v_anio < 1 or v_anio > 9999 or v_mes < 1 or v_mes > 12 then
        raise exception 'Invalid mes id';
    end if;

    v_desde := make_date(v_anio, v_mes, 1);
    v_hasta := (v_desde + interval '1 month')::date;

    return query
    select public._pedido_json(p.id)
    from public.pedido p
    where p.fecha_entrega >= v_desde and p.fecha_entrega < v_hasta
    order by p.id;
end;
$$;

create or replace function public.sincronizar_meses()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    delete from public.mes m where m.id is not null;

    insert into public.mes (id, mes, anio, ganancia_total, cantidad_pedidos)
    select
        extract(year from p.fecha_entrega)::integer * 100 + extract(month from p.fecha_entrega)::integer,
        extract(month from p.fecha_entrega)::integer,
        extract(year from p.fecha_entrega)::integer,
        coalesce(sum(case when p.estado = 'entregado' then p.precio_ganancia else null end), 0),
        count(p.id)::integer
    from public.pedido p
    where p.fecha_entrega is not null
    group by 1, 2, 3;
end;
$$;

create or replace function public.listar_meses()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();
    perform public.sincronizar_meses();

    return query
    select public._mes_json(m.id)
    from public.mes m
    order by m.id desc;
end;
$$;

create or replace function public.obtener_mes(p_id integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_anio integer;
    v_mes integer;
    v_desde date;
    v_hasta date;
    v_cantidad bigint;
begin
    perform public._require_admin();

    if p_id is null then
        raise exception 'Invalid mes id';
    end if;

    v_anio := p_id / 100;
    v_mes := p_id % 100;

    if v_anio < 1 or v_anio > 9999 or v_mes < 1 or v_mes > 12 then
        raise exception 'Invalid mes id';
    end if;

    v_desde := make_date(v_anio, v_mes, 1);
    v_hasta := (v_desde + interval '1 month')::date;

    perform public._sincronizar_mes(v_anio, v_mes);

    select count(p.id) into v_cantidad
    from public.pedido p
    where p.fecha_entrega >= v_desde and p.fecha_entrega < v_hasta;

    if coalesce(v_cantidad, 0) = 0 then
        delete from public.mes m where m.id = p_id or (m.anio = v_anio and m.mes = v_mes);
        return jsonb_build_object(
            'id', p_id,
            'mes', v_mes,
            'anio', v_anio,
            'gananciaTotal', 0,
            'cantidadPedidos', 0
        );
    end if;

    return public._mes_json(p_id);
end;
$$;

create or replace function public.obtener_inversion_total()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    insert into public.inversion_total (id, inversion, inversion_dolares, inversion_fija)
    values (1, 0, 0, 0)
    on conflict (id) do nothing;

    return public._inversion_json();
end;
$$;

create or replace function public.actualizar_inversion_total(p_inversion jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_inversion numeric(14,2);
    v_inversion_dolares numeric(14,2);
    v_inversion_fija numeric(14,2);
begin
    perform public._require_admin();

    if p_inversion is null or jsonb_typeof(p_inversion) <> 'object' then
        raise exception 'Invalid inversion';
    end if;

    v_inversion := coalesce(public._num(p_inversion -> 'inversion'), 0);
    v_inversion_dolares := coalesce(public._num(p_inversion -> 'inversionDolares'), public._num(p_inversion -> 'inversion_dolares'), 0);
    v_inversion_fija := coalesce(public._num(p_inversion -> 'inversionFija'), public._num(p_inversion -> 'inversion_fija'), 0);

    insert into public.inversion_total (id, inversion, inversion_dolares, inversion_fija)
    values (1, 0, 0, 0)
    on conflict (id) do nothing;

    perform 1 from public.inversion_total where id = 1 for update;

    update public.inversion_total
    set inversion = v_inversion,
        inversion_dolares = v_inversion_dolares,
        inversion_fija = v_inversion_fija
    where id = 1;

    return public._inversion_json();
end;
$$;

create or replace function public.listar_viajes()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._viaje_json(v.id)
    from public.viaje v
    order by v.id;
end;
$$;

create or replace function public.obtener_viaje(p_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_resultado jsonb;
begin
    perform public._require_admin();

    select public._viaje_json(v.id) into v_resultado
    from public.viaje v
    where v.id = p_id;

    if v_resultado is null then
        raise exception 'Viaje no encontrado';
    end if;

    return v_resultado;
end;
$$;

create or replace function public.crear_viaje(p_viaje jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
    v_inversion numeric(14,2);
    v_fecha date;
begin
    perform public._require_admin();

    if p_viaje is null or jsonb_typeof(p_viaje) <> 'object' then
        raise exception 'Invalid viaje';
    end if;

    v_inversion := coalesce(public._num(p_viaje -> 'inversion'), 0);
    v_fecha := case
        when p_viaje ? 'fechaCreacion' then public._date(p_viaje -> 'fechaCreacion')
        else current_date
    end;
    v_fecha := coalesce(v_fecha, current_date);

    insert into public.viaje (inversion, fecha_creacion)
    values (v_inversion, v_fecha)
    returning id into v_id;

    perform public._ajustar_inversion_fija(-v_inversion);

    if p_viaje ? 'productos' and jsonb_typeof(p_viaje -> 'productos') <> 'null' then
        perform public._replace_productos(v_id, p_viaje -> 'productos');
    end if;

    return public._viaje_json(v_id);
end;
$$;

create or replace function public.actualizar_viaje(p_id bigint, p_viaje jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_old_inversion numeric(14,2);
    v_old_fecha date;
    v_new_inversion numeric(14,2);
    v_new_fecha date;
begin
    perform public._require_admin();

    if p_viaje is null or jsonb_typeof(p_viaje) <> 'object' then
        raise exception 'Invalid viaje';
    end if;

    select v.inversion, v.fecha_creacion
    into v_old_inversion, v_old_fecha
    from public.viaje v
    where v.id = p_id
    for update;

    if not found then
        raise exception 'Viaje no encontrado';
    end if;

    v_new_inversion := case
        when p_viaje ? 'inversion' then coalesce(public._num(p_viaje -> 'inversion'), 0)
        else coalesce(v_old_inversion, 0)
    end;
    v_new_fecha := case
        when p_viaje ? 'fechaCreacion' then public._date(p_viaje -> 'fechaCreacion')
        else v_old_fecha
    end;

    update public.viaje v
    set inversion = v_new_inversion,
        fecha_creacion = v_new_fecha
    where v.id = p_id;

    perform public._ajustar_inversion_fija(coalesce(v_old_inversion, 0) - v_new_inversion);

    if p_viaje ? 'productos' and jsonb_typeof(p_viaje -> 'productos') <> 'null' then
        perform public._replace_productos(p_id, p_viaje -> 'productos');
    end if;

    return public._viaje_json(p_id);
end;
$$;

create or replace function public.eliminar_viaje(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_inversion numeric(14,2);
begin
    perform public._require_admin();

    select v.inversion into v_inversion
    from public.viaje v
    where v.id = p_id
    for update;

    if not found then
        raise exception 'Viaje no encontrado';
    end if;

    perform public._ajustar_inversion_fija(coalesce(v_inversion, 0));

    delete from public.viaje v where v.id = p_id;
end;
$$;

create or replace function public.listar_productos_de_viaje(p_viaje_id bigint)
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._producto_json(pr.id)
    from public.producto pr
    where pr.viaje_id = p_viaje_id
    order by pr.id;
end;
$$;

create or replace function public.agregar_producto(p_viaje_id bigint, p_producto jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
begin
    perform public._require_admin();

    if p_producto is null or jsonb_typeof(p_producto) <> 'object' then
        raise exception 'Invalid producto';
    end if;

    if not exists (select 1 from public.viaje v where v.id = p_viaje_id) then
        raise exception 'Viaje no encontrado';
    end if;

    insert into public.producto (nombre, cantidad, costo_por_unidad, viaje_id)
    values (
        public._text(p_producto -> 'nombre'),
        coalesce(public._int(p_producto -> 'cantidad'), 0),
        coalesce(public._num(p_producto -> 'costoPorUnidad'), public._num(p_producto -> 'costo_por_unidad'), 0),
        p_viaje_id
    )
    returning id into v_id;

    return public._producto_json(v_id);
end;
$$;

create or replace function public.actualizar_producto(p_id bigint, p_producto jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_nombre text;
    v_cantidad integer;
    v_costo numeric(14,2);
begin
    perform public._require_admin();

    if p_producto is null or jsonb_typeof(p_producto) <> 'object' then
        raise exception 'Invalid producto';
    end if;

    select pr.nombre, pr.cantidad, pr.costo_por_unidad
    into v_nombre, v_cantidad, v_costo
    from public.producto pr
    where pr.id = p_id
    for update;

    if not found then
        raise exception 'Producto no encontrado';
    end if;

    v_nombre := case when p_producto ? 'nombre' then public._text(p_producto -> 'nombre') else v_nombre end;
    v_cantidad := case
        when p_producto ? 'cantidad' then coalesce(public._int(p_producto -> 'cantidad'), 0)
        else coalesce(v_cantidad, 0)
    end;
    v_costo := case
        when p_producto ? 'costoPorUnidad' or p_producto ? 'costo_por_unidad'
            then coalesce(public._num(p_producto -> 'costoPorUnidad'), public._num(p_producto -> 'costo_por_unidad'), 0)
        else coalesce(v_costo, 0)
    end;

    update public.producto pr
    set nombre = v_nombre,
        cantidad = v_cantidad,
        costo_por_unidad = v_costo
    where pr.id = p_id;

    return public._producto_json(p_id);
end;
$$;

create or replace function public.eliminar_producto(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    delete from public.producto pr where pr.id = p_id;
end;
$$;

create or replace function public.listar_arreglos()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._arreglo_json(a.id)
    from public.arreglo a
    order by a.id;
end;
$$;

create or replace function public.crear_arreglo(p_arreglo jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
begin
    perform public._require_admin();

    if p_arreglo is null or jsonb_typeof(p_arreglo) <> 'object' then
        raise exception 'Invalid arreglo';
    end if;

    insert into public.arreglo (
        nombre,
        descripcion,
        precio_venta,
        cantidad_flores,
        color_flores,
        emoji,
        gradiente,
        imagen_url,
        activo,
        orden
    )
    values (
        public._text(p_arreglo -> 'nombre'),
        public._text(p_arreglo -> 'descripcion'),
        coalesce(public._num(p_arreglo -> 'precioVenta'), 0),
        coalesce(public._int(p_arreglo -> 'cantidadFlores'), 0),
        public._text(p_arreglo -> 'colorFlores'),
        public._text(p_arreglo -> 'emoji'),
        public._text(p_arreglo -> 'gradiente'),
        public._text(p_arreglo -> 'imagenUrl'),
        true,
        coalesce(public._int(p_arreglo -> 'orden'), 0)
    )
    returning id into v_id;

    update public.arreglo a set activo = false where a.id <> v_id;

    if p_arreglo ? 'accesorios' then
        perform public._replace_arreglo_accesorios(v_id, p_arreglo -> 'accesorios');
    end if;

    return public._arreglo_json(v_id);
end;
$$;

create or replace function public.actualizar_arreglo(p_id bigint, p_arreglo jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_nombre text;
    v_descripcion text;
    v_precio_venta numeric(14,2);
    v_cantidad_flores integer;
    v_color_flores text;
    v_emoji text;
    v_gradiente text;
    v_imagen_url text;
    v_orden integer;
begin
    perform public._require_admin();

    if p_arreglo is null or jsonb_typeof(p_arreglo) <> 'object' then
        raise exception 'Invalid arreglo';
    end if;

    select
        a.nombre,
        a.descripcion,
        a.precio_venta,
        a.cantidad_flores,
        a.color_flores,
        a.emoji,
        a.gradiente,
        a.imagen_url,
        a.orden
    into
        v_nombre,
        v_descripcion,
        v_precio_venta,
        v_cantidad_flores,
        v_color_flores,
        v_emoji,
        v_gradiente,
        v_imagen_url,
        v_orden
    from public.arreglo a
    where a.id = p_id
    for update;

    if not found then
        raise exception 'Arreglo no encontrado';
    end if;

    v_nombre := case when p_arreglo ? 'nombre' then public._text(p_arreglo -> 'nombre') else v_nombre end;
    v_descripcion := case when p_arreglo ? 'descripcion' then public._text(p_arreglo -> 'descripcion') else v_descripcion end;
    v_precio_venta := case
        when p_arreglo ? 'precioVenta' then coalesce(public._num(p_arreglo -> 'precioVenta'), 0)
        else coalesce(v_precio_venta, 0)
    end;
    v_cantidad_flores := case
        when p_arreglo ? 'cantidadFlores' then coalesce(public._int(p_arreglo -> 'cantidadFlores'), 0)
        else coalesce(v_cantidad_flores, 0)
    end;
    v_color_flores := case when p_arreglo ? 'colorFlores' then public._text(p_arreglo -> 'colorFlores') else v_color_flores end;
    v_emoji := case when p_arreglo ? 'emoji' then public._text(p_arreglo -> 'emoji') else v_emoji end;
    v_gradiente := case when p_arreglo ? 'gradiente' then public._text(p_arreglo -> 'gradiente') else v_gradiente end;
    v_imagen_url := case when p_arreglo ? 'imagenUrl' then public._text(p_arreglo -> 'imagenUrl') else v_imagen_url end;
    v_orden := case
        when p_arreglo ? 'orden' then coalesce(public._int(p_arreglo -> 'orden'), 0)
        else coalesce(v_orden, 0)
    end;

    update public.arreglo a
    set nombre = v_nombre,
        descripcion = v_descripcion,
        precio_venta = v_precio_venta,
        cantidad_flores = v_cantidad_flores,
        color_flores = v_color_flores,
        emoji = v_emoji,
        gradiente = v_gradiente,
        imagen_url = v_imagen_url,
        activo = true,
        orden = v_orden
    where a.id = p_id;

    update public.arreglo a set activo = false where a.id <> p_id;

    if p_arreglo ? 'accesorios' then
        perform public._replace_arreglo_accesorios(p_id, p_arreglo -> 'accesorios');
    end if;

    return public._arreglo_json(p_id);
end;
$$;

create or replace function public.eliminar_arreglo(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    delete from public.arreglo_accesorio aa where aa.arreglo_id = p_id;
    delete from public.arreglo a where a.id = p_id;
end;
$$;

create or replace function public.listar_accesorios_admin()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._accesorio_json(a.id)
    from public.accesorio a
    order by lower(a.nombre), a.id;
end;
$$;

create or replace function public.crear_accesorio(p_accesorio jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
    v_nombre text;
    v_precio numeric(14,2);
begin
    perform public._require_admin();

    if p_accesorio is null or jsonb_typeof(p_accesorio) <> 'object' then
        raise exception 'Invalid accesorio';
    end if;

    v_nombre := public._text(p_accesorio -> 'nombre');
    v_precio := coalesce(public._num(p_accesorio -> 'precio'), 0);

    if v_nombre is null then
        raise exception 'Nombre de accesorio requerido';
    end if;

    if exists (select 1 from public.accesorio a where lower(btrim(a.nombre)) = lower(v_nombre)) then
        raise exception 'Nombre de accesorio duplicado' using errcode = '23505';
    end if;

    insert into public.accesorio (nombre, precio)
    values (v_nombre, v_precio)
    returning id into v_id;

    return public._accesorio_json(v_id);
end;
$$;

create or replace function public.actualizar_accesorio(p_id bigint, p_accesorio jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_nombre text;
    v_precio numeric(14,2);
begin
    perform public._require_admin();

    if p_accesorio is null or jsonb_typeof(p_accesorio) <> 'object' then
        raise exception 'Invalid accesorio';
    end if;

    select a.nombre, a.precio into v_nombre, v_precio
    from public.accesorio a
    where a.id = p_id
    for update;

    if not found then
        raise exception 'Accesorio no encontrado';
    end if;

    if p_accesorio ? 'nombre' then
        v_nombre := public._text(p_accesorio -> 'nombre');

        if v_nombre is null then
            raise exception 'Nombre de accesorio requerido';
        end if;

        if exists (
            select 1
            from public.accesorio a
            where a.id <> p_id and lower(btrim(a.nombre)) = lower(v_nombre)
        ) then
            raise exception 'Nombre de accesorio duplicado' using errcode = '23505';
        end if;
    end if;

    if p_accesorio ? 'precio' then
        v_precio := coalesce(public._num(p_accesorio -> 'precio'), 0);
    end if;

    update public.accesorio a
    set nombre = v_nombre,
        precio = v_precio
    where a.id = p_id;

    return public._accesorio_json(p_id);
end;
$$;

create or replace function public.eliminar_accesorio(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    delete from public.accesorio a where a.id = p_id;
end;
$$;

create or replace function public.listar_colores()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    return query
    select public._color_json(c.id)
    from public.color_flor c
    order by c.orden, lower(c.nombre), c.id;
end;
$$;

create or replace function public.crear_color(p_color jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
    v_nombre text;
    v_hex text;
    v_activo boolean;
    v_orden integer;
    v_base_slug text;
    v_valor text;
    v_sufijo integer := 1;
begin
    perform public._require_admin();

    if p_color is null or jsonb_typeof(p_color) <> 'object' then
        raise exception 'Invalid color';
    end if;

    v_nombre := public._text(p_color -> 'nombre');

    if v_nombre is null then
        raise exception 'Nombre de color requerido';
    end if;

    if exists (select 1 from public.color_flor c where lower(btrim(c.nombre)) = lower(v_nombre)) then
        raise exception 'Nombre de color duplicado' using errcode = '23505';
    end if;

    v_hex := lower(btrim(coalesce(public._text(p_color -> 'hex'), '#000000')));

    if v_hex !~ '^#[0-9a-f]{6}$' then
        raise exception 'Hex inválido';
    end if;

    v_activo := coalesce(public._bool(p_color -> 'activo'), true);
    v_orden := coalesce(public._int(p_color -> 'orden'), 0);
    v_base_slug := public._slug(coalesce(public._text(p_color -> 'valor'), v_nombre, 'color'));
    v_valor := v_base_slug;

    while exists (
        select 1
        from public.color_flor c
        where lower(btrim(c.valor)) = lower(v_valor)
    ) loop
        v_valor := v_base_slug || '-' || v_sufijo::text;
        v_sufijo := v_sufijo + 1;
    end loop;

    insert into public.color_flor (valor, nombre, hex, activo, orden)
    values (v_valor, v_nombre, v_hex, v_activo, v_orden)
    returning id into v_id;

    return public._color_json(v_id);
end;
$$;

create or replace function public.actualizar_color(p_id bigint, p_color jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_valor text;
    v_nombre text;
    v_hex text;
    v_activo boolean;
    v_orden integer;
    v_base_slug text;
    v_sufijo integer := 1;
    v_cambiar_valor boolean := false;
begin
    perform public._require_admin();

    if p_color is null or jsonb_typeof(p_color) <> 'object' then
        raise exception 'Invalid color';
    end if;

    select c.valor, c.nombre, c.hex, c.activo, c.orden
    into v_valor, v_nombre, v_hex, v_activo, v_orden
    from public.color_flor c
    where c.id = p_id
    for update;

    if not found then
        raise exception 'Color no encontrado';
    end if;

    if p_color ? 'nombre' then
        v_nombre := public._text(p_color -> 'nombre');

        if v_nombre is null then
            raise exception 'Nombre de color requerido';
        end if;

        if exists (
            select 1
            from public.color_flor c
            where c.id <> p_id and lower(btrim(c.nombre)) = lower(v_nombre)
        ) then
            raise exception 'Nombre de color duplicado' using errcode = '23505';
        end if;

        v_cambiar_valor := true;
    end if;

    if p_color ? 'valor' then
        v_cambiar_valor := true;
    end if;

    if p_color ? 'hex' then
        v_hex := lower(btrim(coalesce(public._text(p_color -> 'hex'), '#000000')));

        if v_hex !~ '^#[0-9a-f]{6}$' then
            raise exception 'Hex inválido';
        end if;
    end if;

    if p_color ? 'activo' then
        v_activo := coalesce(public._bool(p_color -> 'activo'), false);
    end if;

    if p_color ? 'orden' then
        v_orden := coalesce(public._int(p_color -> 'orden'), 0);
    end if;

    if v_cambiar_valor then
        v_base_slug := public._slug(coalesce(public._text(p_color -> 'valor'), v_nombre, 'color'));
        v_valor := v_base_slug;

        while exists (
            select 1
            from public.color_flor c
            where c.id <> p_id and lower(btrim(c.valor)) = lower(v_valor)
        ) loop
            v_valor := v_base_slug || '-' || v_sufijo::text;
            v_sufijo := v_sufijo + 1;
        end loop;
    end if;

    update public.color_flor c
    set valor = v_valor,
        nombre = v_nombre,
        hex = v_hex,
        activo = v_activo,
        orden = v_orden
    where c.id = p_id;

    return public._color_json(p_id);
end;
$$;

create or replace function public.eliminar_color(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
    perform public._require_admin();

    delete from public.color_flor c where c.id = p_id;
end;
$$;

create or replace function public.listar_arreglos_activos()
returns setof jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_id bigint;
begin
    for v_id in
        select a.id
        from public.arreglo a
        where a.activo is true
        order by a.orden, a.id
    loop
        return next public._arreglo_json(v_id);
    end loop;
end;
$$;
