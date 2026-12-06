import { BillerDirectoryPage, IdSignInPage } from './pages/Embedded';
import { WhatsNewPage } from './pages/WhatsNew';
import { useEffect } from 'react';
import { HashRouter, Link, Route, Routes, useNavigate } from 'react-router-dom';
import { AuthProvider, useAuth } from './app/auth';
import { useDocumentTitle } from './app/hooks';
import { AppShell, PublicOnly } from './components/Layout';
import { EmptyState, ToastProvider } from './components/ui';
import { AccountDetailPage, AccountsPage } from './pages/Accounts';
import { ForgotPasswordPage, LoginPage, RegisterPage } from './pages/Auth';
import { RecipientsPage } from './pages/Recipients';
import { BillsPage } from './pages/Bills';
import { CardsPage } from './pages/Cards';
import { DashboardPage } from './pages/Dashboard';
import { PlaygroundPage } from './pages/Playground';
import { ProfilePage, SettingsPage } from './pages/Profile';
import { StatementsPage } from './pages/Statements';
import { NotificationsPage, SupportPage, TicketPage } from './pages/Support';
import { TransactionsPage } from './pages/Transactions';
import { TransferPage } from './pages/Transfer';

function NotFound() {
  useDocumentTitle('Page not found');
  return <EmptyState title="We couldn’t find that page" message="The link may be wrong or the page may have moved." actions={<Link to="/" className="bob-btn bob-btn--primary" data-testid="notfound-home">Go to dashboard</Link>} testId="not-found" />;
}

/** When a session expires mid-use, send the user to sign in with the reason shown. */
function SessionWatcher() {
  const { user, ready, notice } = useAuth();
  const navigate = useNavigate();
  useEffect(() => {
    if (ready && !user && notice) navigate('/login', { replace: true });
  }, [ready, user, notice, navigate]);
  return null;
}

export default function App() {
  return (
    <HashRouter>
      <ToastProvider>
        <AuthProvider>
          <SessionWatcher />
          <Routes>
            <Route path="/login" element={<PublicOnly><LoginPage /></PublicOnly>} />
            <Route path="/register" element={<PublicOnly><RegisterPage /></PublicOnly>} />
            <Route path="/forgot-password" element={<PublicOnly><ForgotPasswordPage /></PublicOnly>} />
            <Route path="/playground" element={<PlaygroundPage />} />
            <Route path="/whats-new" element={<WhatsNewPage />} />
            <Route path="/id" element={<IdSignInPage />} />
            <Route path="/embed/billers" element={<BillerDirectoryPage />} />
            <Route element={<AppShell />}>
              <Route index element={<DashboardPage />} />
              <Route path="accounts" element={<AccountsPage />} />
              <Route path="accounts/:id" element={<AccountDetailPage />} />
              <Route path="transfer" element={<TransferPage />} />
              <Route path="recipients" element={<RecipientsPage />} />
              <Route path="transactions" element={<TransactionsPage />} />
              <Route path="cards" element={<CardsPage />} />
              <Route path="bills" element={<BillsPage />} />
              <Route path="statements" element={<StatementsPage />} />
              <Route path="notifications" element={<NotificationsPage />} />
              <Route path="support" element={<SupportPage />} />
              <Route path="support/:id" element={<TicketPage />} />
              <Route path="profile" element={<ProfilePage />} />
              <Route path="settings" element={<SettingsPage />} />
              <Route path="*" element={<NotFound />} />
            </Route>
          </Routes>
        </AuthProvider>
      </ToastProvider>
    </HashRouter>
  );
}
