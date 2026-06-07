"""
Role-based access control and user-scope enforcement.
"""
from enum import Enum
from fastapi import HTTPException


class PlatformRole(str, Enum):
    USER = "user"
    ADMIN = "admin"


def user_role(user: dict) -> PlatformRole:
    return PlatformRole.ADMIN if user.get("is_admin") else PlatformRole.USER


def require_role(user: dict, *allowed: PlatformRole) -> dict:
    role = user_role(user)
    if role not in allowed:
        raise HTTPException(status_code=403, detail="Insufficient permissions")
    return user


def require_admin(user: dict) -> dict:
    return require_role(user, PlatformRole.ADMIN)


def require_same_user(current_user: dict, resource_user_id: str) -> None:
    """Ensure authenticated user can only access their own UID unless admin."""
    if not resource_user_id:
        raise HTTPException(status_code=400, detail="User id is required")
    if current_user.get("id") == resource_user_id:
        return
    if current_user.get("is_admin"):
        return
    raise HTTPException(status_code=403, detail="Access denied")


def scoped_user_filter(current_user: dict, *, allow_admin_all: bool = False) -> dict:
    """Mongo filter fragment locking queries to the current user's UID."""
    if allow_admin_all and current_user.get("is_admin"):
        return {}
    return {"user_id": current_user["id"]}
