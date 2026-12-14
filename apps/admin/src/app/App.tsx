import { BrowserRouter, Route, Routes } from 'react-router-dom';
import { AdminLayout } from '../components/layout/AdminLayout';
import { NAV_ITEMS } from '../features/navigation/navigation';
import { DashboardPage } from '../pages/DashboardPage';
import { LoginPage } from '../pages/LoginPage';
import { SectionPage } from '../pages/SectionPage';

export function App() {
  return (
    <BrowserRouter>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route element={<AdminLayout />}>
          <Route index element={<DashboardPage />} />
          {NAV_ITEMS.filter((i) => i.path !== '/').map((i) => <Route key={i.path} path={i.path} element={<SectionPage />} />)}
          <Route path="*" element={<h1>Not found</h1>} />
        </Route>
      </Routes>
    </BrowserRouter>
  );
}
