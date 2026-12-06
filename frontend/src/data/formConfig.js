const STORAGE_KEY = 'adybloom:form-config';

export const FORM_CONFIG_DEFAULT = {
  id: 'default',
  nombre: 'Arreglo personalizado',
  descripcion: '',
  precioVenta: 120000,
  cantidadFlores: 24,
  colorFlores: '',
  emoji: '💐',
  gradiente: 'linear-gradient(160deg, #faead6, #efbe8f)',
  imagenUrl: '',
  activo: true,
  orden: 0,
};

export function normalizarFormConfig(config) {
  if (!config || typeof config !== 'object') {
    return { ...FORM_CONFIG_DEFAULT };
  }
  const cantidadFlores = Math.max(1, Number(config.cantidadFlores) || FORM_CONFIG_DEFAULT.cantidadFlores);
  const precioVenta = Math.round(Number(config.precioVenta) || 0);
  return {
    id: config.id ?? 'default',
    nombre: String(config.nombre || FORM_CONFIG_DEFAULT.nombre).trim() || FORM_CONFIG_DEFAULT.nombre,
    descripcion: String(config.descripcion || '').trim(),
    precioVenta: precioVenta > 0 ? precioVenta : FORM_CONFIG_DEFAULT.precioVenta,
    cantidadFlores,
    colorFlores: config.colorFlores || '',
    emoji: String(config.emoji || FORM_CONFIG_DEFAULT.emoji).trim() || FORM_CONFIG_DEFAULT.emoji,
    gradiente: String(config.gradiente || FORM_CONFIG_DEFAULT.gradiente).trim() || FORM_CONFIG_DEFAULT.gradiente,
    imagenUrl: String(config.imagenUrl || '').trim(),
    activo: config.activo !== false,
    orden: Number(config.orden) || 0,
  };
}

export function obtenerFormConfig() {
  if (typeof window === 'undefined') {
    return { ...FORM_CONFIG_DEFAULT };
  }
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) {
      return { ...FORM_CONFIG_DEFAULT };
    }
    const parsed = JSON.parse(raw);
    return normalizarFormConfig(parsed);
  } catch {
    return { ...FORM_CONFIG_DEFAULT };
  }
}

export function guardarFormConfig(config) {
  if (typeof window === 'undefined') {
    return normalizarFormConfig(config);
  }
  const normalizado = normalizarFormConfig(config);
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(normalizado));
  } catch {
    // ignore
  }
  try {
    window.dispatchEvent(new CustomEvent('adybloom:config-actualizada', { detail: normalizado }));
  } catch {
    // ignore
  }
  try {
    window.dispatchEvent(new StorageEvent('storage', { key: STORAGE_KEY }));
  } catch {
    // ignore
  }
  return normalizado;
}

export function resetFormConfig() {
  return guardarFormConfig(FORM_CONFIG_DEFAULT);
}
