import React from "react";
import "@/App.css";
import "@/styles/eco-design.css";
import { BrowserRouter, Routes, Route, Navigate } from "react-router-dom";
import { Toaster } from "sonner";
import { Loader2 } from "lucide-react";

import LandingPage from "./components/LandingPage";
import Layout from "./components/Layout";
import { ErrorBoundary, NotFoundPage } from "./components/ErrorPages";
import {
  AuthProvider,
  useAuth,
  AppLockProvider,
  useAppLock,
  ThemeProvider,
  useTheme,
  LanguageProvider,
} from "./contexts";
import AppUnlockPage from "./pages/AppUnlockPage";
import {
  LoginPage,
  RegisterPage,
  ForgotPINPage,
  Dashboard,
  HistoryPage,
  PaymentCallbackPage,
  ProfilePage,
  SavedAccountsPage,
  AdminDashboard,
  QRCodePage,
  InsightsPage,
  BuyTokenPage,
  SubscriptionDashboardPage,
  RealTimeMonitoringPage,
  OrganizationDashboardPage,
  SmartAutomationPage,
  MalawiFeaturesPage,
  ServicesPage,
  RequestsPage,
} from "./pages";

const ProtectedRoute = ({ children }) => {
  const { user, loading } = useAuth();
  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-background">
        <Loader2 className="w-8 h-8 animate-spin text-primary" />
      </div>
    );
  }
  if (!user) return <Navigate to="/welcome" replace />;
  return children;
};

const AdminRoute = ({ children }) => {
  const { user, loading } = useAuth();
  const { unlocked, loading: lockLoading, guardEnabled } = useAppLock();

  if (loading || lockLoading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-background">
        <Loader2 className="w-8 h-8 animate-spin text-primary" />
      </div>
    );
  }
  if (!user) return <Navigate to="/login" replace />;
  if (!user.is_admin) return <Navigate to="/" replace />;
  if (guardEnabled && !unlocked) {
    return <AppUnlockPage />;
  }
  return children;
};

const ToasterWithTheme = () => {
  const { theme } = useTheme();
  return (
    <Toaster
      position="top-center"
      toastOptions={{
        style:
          theme === "dark"
            ? {
                background: "#18181b",
                color: "#fafafa",
                border: "1px solid #27272a",
              }
            : {
                background: "#ffffff",
                color: "#09090b",
                border: "1px solid #e4e4e7",
              },
      }}
    />
  );
};

function App() {
  return (
    <ThemeProvider>
      <LanguageProvider>
        <AppLockProvider>
          <AuthProvider>
            <ErrorBoundary>
            <div className="App">
              <ToasterWithTheme />
              <BrowserRouter>
              <Routes>
                <Route path="/welcome" element={<LandingPage />} />
                <Route path="/login" element={<LoginPage />} />
                <Route path="/register" element={<RegisterPage />} />
                <Route path="/forgot-pin" element={<ForgotPINPage />} />

                <Route
                  path="/"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <Dashboard />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/buy"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <BuyTokenPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/bills"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <HistoryPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route path="/history" element={<Navigate to="/bills" replace />} />
                <Route
                  path="/services"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <ServicesPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/requests"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <RequestsPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/accounts"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <SavedAccountsPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route path="/meters" element={<Navigate to="/monitoring" replace />} />
                <Route
                  path="/subscriptions"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <SubscriptionDashboardPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/monitoring"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <RealTimeMonitoringPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/organization"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <OrganizationDashboardPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/smart"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <SmartAutomationPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/features"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <MalawiFeaturesPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/profile"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <ProfilePage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/qr"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <QRCodePage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/insights"
                  element={
                    <ProtectedRoute>
                      <Layout>
                        <InsightsPage />
                      </Layout>
                    </ProtectedRoute>
                  }
                />
                <Route
                  path="/admin"
                  element={
                    <AdminRoute>
                      <Layout>
                        <AdminDashboard />
                      </Layout>
                    </AdminRoute>
                  }
                />
                <Route path="/payment/callback" element={<PaymentCallbackPage />} />
                <Route path="*" element={<NotFoundPage />} />
              </Routes>
              </BrowserRouter>
            </div>
            </ErrorBoundary>
          </AuthProvider>
        </AppLockProvider>
      </LanguageProvider>
    </ThemeProvider>
  );
}

export default App;
