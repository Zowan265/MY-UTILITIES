"""
Routes package - All API routes
"""
from .auth import router as auth_router
from .admin import router as admin_router
from .providers import router as providers_router
from .transactions import router as transactions_router
from .dashboard import router as dashboard_router
from .flutter import router as flutter_router
from .health import router as health_router

__all__ = [
    'auth_router',
    'admin_router', 
    'providers_router',
    'transactions_router',
    'dashboard_router',
    'flutter_router',
    'health_router',
]
