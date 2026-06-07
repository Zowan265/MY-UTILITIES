import React from "react";
import { Link } from "react-router-dom";
import { AlertTriangle, Home, RefreshCw } from "lucide-react";

const ErrorPageShell = ({ code, title, message, showRetry = false, onRetry }) => (
  <div className="min-h-screen flex items-center justify-center bg-background px-4">
    <div className="max-w-md w-full text-center space-y-6">
      <div className="mx-auto w-16 h-16 rounded-full bg-destructive/10 flex items-center justify-center">
        <AlertTriangle className="w-8 h-8 text-destructive" />
      </div>
      <div>
        <p className="text-sm font-medium text-muted-foreground">{code}</p>
        <h1 className="text-2xl font-semibold mt-1">{title}</h1>
        <p className="text-muted-foreground mt-3">{message}</p>
      </div>
      <div className="flex flex-col sm:flex-row gap-3 justify-center">
        <Link
          to="/welcome"
          className="inline-flex items-center justify-center gap-2 rounded-lg bg-primary px-4 py-2 text-primary-foreground"
        >
          <Home className="w-4 h-4" />
          Go home
        </Link>
        {showRetry && (
          <button
            type="button"
            onClick={onRetry}
            className="inline-flex items-center justify-center gap-2 rounded-lg border px-4 py-2"
          >
            <RefreshCw className="w-4 h-4" />
            Try again
          </button>
        )}
      </div>
    </div>
  </div>
);

export const NotFoundPage = () => (
  <ErrorPageShell
    code="404"
    title="Page not found"
    message="The page you requested does not exist or may have moved."
  />
);

export const ServerErrorPage = ({ onRetry }) => (
  <ErrorPageShell
    code="500"
    title="Something went wrong"
    message="We hit an unexpected error. Please try again in a moment."
    showRetry={Boolean(onRetry)}
    onRetry={onRetry}
  />
);

export class ErrorBoundary extends React.Component {
  constructor(props) {
    super(props);
    this.state = { hasError: false };
  }

  static getDerivedStateFromError() {
    return { hasError: true };
  }

  componentDidCatch(error, info) {
    console.error("UI error boundary caught:", error, info);
  }

  render() {
    if (this.state.hasError) {
      return (
        <ServerErrorPage
          onRetry={() => this.setState({ hasError: false })}
        />
      );
    }
    return this.props.children;
  }
}

export default ErrorBoundary;
