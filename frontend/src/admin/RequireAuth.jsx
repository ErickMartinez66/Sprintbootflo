import { useEffect, useState } from 'react';
import { Navigate, useLocation } from 'react-router-dom';
import { esAdmin, observarAuth, obtenerSesion } from '../auth.js';

function RequireAuth({ children }) {
  const location = useLocation();
  const [sesion, setSesion] = useState(null);
  const [cargando, setCargando] = useState(true);

  useEffect(() => {
    let activo = true;
    let listo = false;
    const aplicar = (nuevaSesion) => {
      if (!activo || !listo) return;
      setSesion(nuevaSesion);
      setCargando(false);
    };
    const desuscribir = observarAuth(aplicar);

    obtenerSesion()
      .then((nuevaSesion) => {
        if (!activo) return;
        listo = true;
        setSesion(nuevaSesion);
        setCargando(false);
      })
      .catch(() => {
        if (!activo) return;
        listo = true;
        setSesion(null);
        setCargando(false);
      });

    return () => {
      activo = false;
      desuscribir();
    };
  }, []);

  if (cargando) {
    return <div className="ruta-cargando">Cargando…</div>;
  }

  if (!sesion || !esAdmin(sesion)) {
    return <Navigate to="/admin/login" replace state={{ from: location }} />;
  }

  return children;
}

export default RequireAuth;
