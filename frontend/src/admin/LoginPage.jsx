import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Flower } from 'lucide-react';
import { cerrarSesion, esAdmin, iniciarSesion, obtenerSesion } from '../auth.js';
import useAosRefreshOnMount from '../hooks/useAosRefreshOnMount.js';
import './admin.css';

function LoginPage() {
  useAosRefreshOnMount();
  const navigate = useNavigate();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [cargando, setCargando] = useState(false);

  useEffect(() => {
    let activo = true;
    (async () => {
      try {
        const sesion = await obtenerSesion();
        if (!activo) return;
        if (sesion && esAdmin(sesion)) {
          navigate('/admin/arreglos', { replace: true });
        } else if (sesion) {
          await cerrarSesion();
        }
      } catch (err) {
        if (activo) setError(err.message);
      }
    })();
    return () => {
      activo = false;
    };
  }, [navigate]);

  const enviar = async (e) => {
    e.preventDefault();
    setError('');
    setCargando(true);

    try {
      const respuesta = await iniciarSesion(email.trim(), password);
      if (respuesta?.session && esAdmin(respuesta.session)) {
        navigate('/admin/arreglos', { replace: true });
        return;
      }
      if (respuesta?.session) {
        await cerrarSesion();
      }
      setError('Este usuario no tiene permisos de administrador.');
    } catch (err) {
      setError(err.message || 'Correo electrónico o contraseña incorrectos.');
    } finally {
      setCargando(false);
    }
  };

  return (
    <div className="admin-login">
      <div className="admin-login-card" data-aos="fade-up">
        <div className="admin-login-cabecera">
          <span className="admin-marca-icono">
            <Flower size={24} aria-hidden="true" />
          </span>
          <div>
            <h1 className="admin-login-titulo">Ady Bloom</h1>
            <p className="admin-login-subtitulo">Panel de administración</p>
          </div>
        </div>

        <form className="admin-login-form" onSubmit={enviar}>
          <div className="campo">
            <label htmlFor="email">Correo electrónico</label>
            <input
              id="email"
              name="email"
              type="email"
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
          </div>

          <div className="campo">
            <label htmlFor="password">Contraseña</label>
            <input
              id="password"
              name="password"
              type="password"
              autoComplete="current-password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
            />
          </div>

          {error && <p className="admin-login-error">{error}</p>}

          <button className="btn btn-primario admin-login-boton" type="submit" disabled={cargando}>
            {cargando ? 'Ingresando...' : 'Ingresar'}
          </button>
        </form>
      </div>
    </div>
  );
}

export default LoginPage;
