import { supabase } from './supabaseClient.js';
import { cerrarSesion, iniciarSesion } from './auth.js';

async function rpc(nombre, parametros = {}) {
  const { data, error } = await supabase.rpc(nombre, parametros);
  if (error) throw new Error(error.message);
  return data;
}

async function consultar(tabla, normalizar) {
  const { data, error } = await supabase.from(tabla).select('*');
  if (error) throw new Error(error.message);
  return (data ?? []).map(normalizar);
}

async function consultarActivos(tabla, normalizar) {
  const { data, error } = await supabase
    .from(tabla)
    .select('*')
    .eq('activo', true);
  if (error) throw new Error(error.message);
  return (data ?? []).map(normalizar);
}

function normalizarAccesorio(fila) {
  return {
    id: fila.id,
    nombre: fila.nombre ?? '',
    precio: Number(fila.precio ?? 0),
  };
}

function normalizarColor(fila) {
  return {
    id: fila.id,
    valor: fila.valor ?? '',
    nombre: fila.nombre ?? '',
    hex: fila.hex ?? '',
    activo: fila.activo !== false,
    orden: Number(fila.orden ?? 0),
  };
}

export function crearPedido(pedido) {
  return rpc('crear_pedido', { p_pedido: pedido });
}

export function eliminarPedido(id) {
  return rpc('eliminar_pedido', { p_id: id });
}

export function actualizarEstadoPedido(id, estado) {
  return rpc('actualizar_estado_pedido', { p_id: id, p_estado: estado });
}

export function loginAdmin(usuario, password) {
  return iniciarSesion(usuario, password);
}

export function logoutAdmin() {
  return cerrarSesion();
}

export function listarMeses() {
  return rpc('listar_meses');
}

export function obtenerMes(id) {
  return rpc('obtener_mes', { p_id: id });
}

export function listarPedidosDelMes(id) {
  return rpc('listar_pedidos_del_mes', { p_id: id });
}

export function sincronizarMeses() {
  return rpc('sincronizar_meses');
}

export function listarViajes() {
  return rpc('listar_viajes');
}

export function obtenerViaje(id) {
  return rpc('obtener_viaje', { p_id: id });
}

export function crearViaje(viaje) {
  return rpc('crear_viaje', { p_viaje: viaje });
}

export function actualizarViaje(id, viaje) {
  return rpc('actualizar_viaje', { p_id: id, p_viaje: viaje });
}

export function eliminarViaje(id) {
  return rpc('eliminar_viaje', { p_id: id });
}

export function listarProductosDeViaje(viajeId) {
  return rpc('listar_productos_de_viaje', { p_viaje_id: viajeId });
}

export function agregarProducto(viajeId, producto) {
  return rpc('agregar_producto', { p_viaje_id: viajeId, p_producto: producto });
}

export function actualizarProducto(productoId, producto) {
  return rpc('actualizar_producto', { p_id: productoId, p_producto: producto });
}

export function eliminarProducto(productoId) {
  return rpc('eliminar_producto', { p_id: productoId });
}

export function listarArreglos() {
  return rpc('listar_arreglos');
}

export function listarAccesorios() {
  return consultar('accesorio', normalizarAccesorio);
}

export function crearAccesorio(accesorio) {
  return rpc('crear_accesorio', { p_accesorio: accesorio });
}

export function actualizarAccesorio(id, accesorio) {
  return rpc('actualizar_accesorio', { p_id: id, p_accesorio: accesorio });
}

export function eliminarAccesorio(id) {
  return rpc('eliminar_accesorio', { p_id: id });
}

export function listarColores() {
  return rpc('listar_colores');
}

export function listarColoresActivos() {
  return consultarActivos('color_flor', normalizarColor);
}

export function crearColor(color) {
  return rpc('crear_color', { p_color: color });
}

export function actualizarColor(id, color) {
  return rpc('actualizar_color', { p_id: id, p_color: color });
}

export function eliminarColor(id) {
  return rpc('eliminar_color', { p_id: id });
}

export function listarArreglosActivos() {
  return rpc('listar_arreglos_activos');
}

export function crearArreglo(arreglo) {
  return rpc('crear_arreglo', { p_arreglo: arreglo });
}

export function actualizarArreglo(id, arreglo) {
  return rpc('actualizar_arreglo', { p_id: id, p_arreglo: arreglo });
}

export function eliminarArreglo(id) {
  return rpc('eliminar_arreglo', { p_id: id });
}

export function obtenerInversionTotal() {
  return rpc('obtener_inversion_total');
}

export function actualizarInversionTotal(inversionTotal) {
  return rpc('actualizar_inversion_total', { p_inversion: inversionTotal });
}

export function formatearPrecio(valor) {
  return new Intl.NumberFormat('es-CO', {
    style: 'currency',
    currency: 'COP',
    maximumFractionDigits: 0,
  }).format(valor);
}

export function formatearFecha(fecha) {
  if (!fecha) return '—';
  const [anio, mes, dia] = fecha.split('-');
  return `${dia}/${mes}/${anio}`;
}
