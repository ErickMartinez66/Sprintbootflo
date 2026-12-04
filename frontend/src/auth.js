import { supabase } from './supabaseClient.js';

export async function obtenerSesion() {
  const { data, error } = await supabase.auth.getSession();
  if (error) throw new Error(error.message);
  return data.session;
}

export async function obtenerUsuario() {
  const { data, error } = await supabase.auth.getUser();
  if (error) throw new Error(error.message);
  return data.user;
}

export async function estaAutenticado() {
  return Boolean(await obtenerSesion());
}

export function esAdmin(sesion) {
  return sesion?.user?.app_metadata?.role === 'admin';
}

export async function iniciarSesion(email, password) {
  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw new Error(error.message);
  return data;
}

export async function cerrarSesion() {
  const { error } = await supabase.auth.signOut();
  if (error) throw new Error(error.message);
}

export function observarAuth(callback) {
  const { data } = supabase.auth.onAuthStateChange((evento, sesion) => callback(sesion, evento));
  return () => data.subscription.unsubscribe();
}
