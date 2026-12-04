import { Link, NavLink, Outlet, useNavigate } from 'react-router-dom';
import './admin.css';
import { Flower, Sprout, CalendarDays, ShoppingBag, Wallet, LogOut } from 'lucide-react';
import { cerrarSesion } from '../auth.js';

function AdminLayout() {
  const navigate = useNavigate();

  const salir = async () => {
    try {
      await cerrarSesion();
    } catch {
    } finally {
      navigate('/admin/login', { replace: true });
    }
  };

  return (
    <div className="admin">
      <aside className="admin-sidebar">
        <div className="admin-marca">
          <span className="admin-marca-icono">
            <Flower size={22} aria-hidden="true" />
          </span>
          <div>
            <strong>Ady Bloom</strong>
            <small>Panel de administración</small>
          </div>
        </div>
        <nav className="admin-menu">
          <NavLink
            to="/admin/arreglos"
            className={({ isActive }) => (isActive ? 'admin-menu-item activo' : 'admin-menu-item')}
          >
            <Sprout size={18} aria-hidden="true" /> Formulario de pedido
          </NavLink>
          <NavLink
            to="/admin/meses"
            className={({ isActive }) => (isActive ? 'admin-menu-item activo' : 'admin-menu-item')}
          >
            <CalendarDays size={18} aria-hidden="true" /> Información por meses
          </NavLink>
          <NavLink
            to="/admin/viajes"
            className={({ isActive }) => (isActive ? 'admin-menu-item activo' : 'admin-menu-item')}
          >
            <ShoppingBag size={18} aria-hidden="true" /> Viajes
          </NavLink>
          <NavLink
            to="/admin/inversion"
            className={({ isActive }) => (isActive ? 'admin-menu-item activo' : 'admin-menu-item')}
          >
            <Wallet size={18} aria-hidden="true" /> Inversión fija
          </NavLink>
        </nav>
        <button type="button" className="admin-volver" onClick={salir}>
          <LogOut size={15} aria-hidden="true" /> Cerrar sesión
        </button>
      </aside>
      <main className="admin-contenido">
        <Outlet />
      </main>
    </div>
  );
}

export default AdminLayout;
