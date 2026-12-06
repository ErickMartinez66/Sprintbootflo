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

    perform public._replace_pedido_accesorios(v_id, p_pedido -> 'accesorios');

    if v_fecha is not null then
        perform public._sincronizar_mes(extract(year from v_fecha)::integer, extract(month from v_fecha)::integer);
    end if;

    return public._pedido_json(v_id);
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
