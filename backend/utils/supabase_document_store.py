"""
Supabase-backed document store adapter.

Goal: Provide a Mongo-like async API (find_one/find/update_one/update_many/etc.)
so the existing backend routes can run unchanged, while using Supabase Postgres
as the backing database.

Implementation approach:
- Store each "Mongo collection" as rows in a single Postgres table.
- Each row contains a JSONB document (the original Mongo document).
- Mongo query/update operators used by this codebase are implemented in Python.

This is intentionally pragmatic for fast migration. It is not a full MongoDB
emulation and may need optimization if you expect very large datasets.
"""

from __future__ import annotations

import asyncio
import json
import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any, Optional

import asyncpg

from utils.config import SUPABASE_DB_CONNECTION_STRING


def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _jsonb(value: dict[str, Any]) -> str:
    return json.dumps(value, default=str)


def _coerce_doc(value: Any) -> dict[str, Any]:
    if isinstance(value, dict):
        return value
    if isinstance(value, str):
        parsed = json.loads(value)
        if isinstance(parsed, dict):
            return parsed
    raise TypeError(f"Expected JSON object document, got {type(value).__name__}")


def _try_parse_datetime(value: Any) -> Any:
    """Parse ISO datetime strings to datetime for comparisons; return original on failure."""
    if isinstance(value, str):
        try:
            # Handles most ISO 8601 strings including ones from datetime.isoformat()
            return datetime.fromisoformat(value.replace("Z", "+00:00"))
        except ValueError:
            return value
    return value


def _coalesce(a: Any, b: Any) -> Any:
    return b if a is None else a


def _get_all_values_by_dotted_path(document: dict[str, Any], dotted_path: str) -> list[Any]:
    """
    Retrieve all matching values for a dotted path.

    Mongo behavior for dotted paths into arrays:
    - if a segment traverses an array, Mongo treats it as matching any element.
    """
    parts = dotted_path.split(".")
    current: list[Any] = [document]

    for part in parts:
        next_values: list[Any] = []
        for c in current:
            if isinstance(c, dict) and part in c:
                next_values.append(c.get(part))
            elif isinstance(c, list):
                # If we hit a list, continue into each element.
                for item in c:
                    if isinstance(item, dict) and part in item:
                        next_values.append(item.get(part))
                    elif isinstance(item, dict) and part not in item:
                        continue
            # else: missing path -> no contribution
        current = next_values

    # Flatten one level if we ended on lists
    flattened: list[Any] = []
    for v in current:
        if isinstance(v, list):
            flattened.extend(v)
        else:
            flattened.append(v)
    return flattened


def _doc_exists(document: dict[str, Any], dotted_path: str) -> bool:
    return len(_get_all_values_by_dotted_path(document, dotted_path)) > 0


def _match_expr(document: dict[str, Any], query: Any) -> bool:
    """Mongo-ish filter evaluator for the subset used in this codebase."""
    if query is None:
        return True
    if isinstance(query, dict) and not query:
        return True

    # Logical operators
    if isinstance(query, dict) and "$and" in query:
        return all(_match_expr(document, q) for q in query["$and"])

    if isinstance(query, dict) and "$or" in query:
        return any(_match_expr(document, q) for q in query["$or"])

    # Field predicates
    if not isinstance(query, dict):
        # Unsupported query types -> strict equality fallback
        return document == query

    for field, cond in query.items():
        # Skip unknown top-level operators
        if field.startswith("$"):
            continue

        values = _get_all_values_by_dotted_path(document, field)

        # Operator form: {"field": {"$ne": ..., "$in": ...}}
        if isinstance(cond, dict):
            for op, op_val in cond.items():
                if op == "$exists":
                    should_exist = bool(op_val)
                    if should_exist != _doc_exists(document, field):
                        return False
                    continue

                if op == "$ne":
                    # Mongo: {$ne: x} matches when field != x OR missing.
                    if len(values) == 0:
                        continue
                    if any(v != op_val for v in values):
                        continue
                    return False

                if op == "$in":
                    if not any(v in op_val for v in values):
                        return False
                    continue

                if op == "$nin":
                    if any(v in op_val for v in values):
                        return False
                    continue

                # Range comparisons (commonly ISO datetime strings in this app)
                if op in ("$gte", "$lte", "$gt", "$lt"):
                    if len(values) == 0:
                        return False
                    parsed_values = [_try_parse_datetime(v) for v in values]
                    parsed_target = _try_parse_datetime(op_val)
                    ok = True
                    if op == "$gte":
                        ok = any(v >= parsed_target for v in parsed_values)
                    elif op == "$lte":
                        ok = any(v <= parsed_target for v in parsed_values)
                    elif op == "$gt":
                        ok = any(v > parsed_target for v in parsed_values)
                    elif op == "$lt":
                        ok = any(v < parsed_target for v in parsed_values)
                    if not ok:
                        return False
                    continue

                # Unknown operator -> fail safe
                return False

        else:
            # Equality form: {"field": value}
            if isinstance(cond, list):
                # Not used in codebase, but keep sane fallback.
                if cond not in values:
                    return False
            else:
                if len(values) == 0:
                    return False
                if not any(v == cond for v in values):
                    return False

    return True


def _set_by_dotted_path(document: dict[str, Any], dotted_path: str, value: Any) -> None:
    """Set value at dotted path, creating nested dicts as needed."""
    parts = dotted_path.split(".")
    cursor: dict[str, Any] = document
    for p in parts[:-1]:
        if p not in cursor or not isinstance(cursor[p], dict):
            cursor[p] = {}
        cursor = cursor[p]
    cursor[parts[-1]] = value


def _inc_by_dotted_path(document: dict[str, Any], dotted_path: str, delta: Any) -> None:
    parts = dotted_path.split(".")
    cursor: dict[str, Any] = document
    for p in parts[:-1]:
        if p not in cursor or not isinstance(cursor[p], dict):
            cursor[p] = {}
        cursor = cursor[p]
    k = parts[-1]
    existing = cursor.get(k)
    if existing is None:
        existing = 0
    cursor[k] = existing + delta


def _apply_update_operators(document: dict[str, Any], update: dict[str, Any]) -> dict[str, Any]:
    """Apply subset of Mongo update operators ($set/$inc/$unset)."""
    if "$set" in update:
        for k, v in update["$set"].items():
            _set_by_dotted_path(document, k, v)

    if "$inc" in update:
        for k, delta in update["$inc"].items():
            _inc_by_dotted_path(document, k, delta)

    if "$unset" in update:
        for k in update["$unset"].keys():
            # Best-effort: unset by path if possible; otherwise ignore.
            parts = k.split(".")
            cursor: Any = document
            for p in parts[:-1]:
                if not isinstance(cursor, dict) or p not in cursor:
                    cursor = None
                    break
                cursor = cursor[p]
            if isinstance(cursor, dict):
                cursor.pop(parts[-1], None)

    return document


def _merge_upsert_base(filter_query: dict[str, Any], update: dict[str, Any]) -> dict[str, Any]:
    """
    Build a base document for upsert when update_one(..., upsert=True) is called.

    We only support the common pattern used in this codebase:
    - filter is simple equality fields
    - update uses $set
    """
    base: dict[str, Any] = {}
    for k, v in (filter_query or {}).items():
        if k.startswith("$"):
            continue
        if isinstance(v, dict) and any(op.startswith("$") for op in v.keys()):
            # Non-trivial operators are ignored for upsert base
            continue
        base[k] = v

    if "$set" in update:
        for k, v in update["$set"].items():
            _set_by_dotted_path(base, k, v)
    return base


@dataclass
class _QueryPlan:
    filter: dict[str, Any]
    projection: Optional[dict[str, Any]] = None
    sort: Optional[list[tuple[str, int]]] = None
    skip: int = 0
    limit: Optional[int] = None


class SupabaseFindCursor:
    def __init__(self, collection: str, store: "SupabaseDocumentStore", plan: _QueryPlan):
        self._collection = collection
        self._store = store
        self._plan = plan

    def sort(self, field: str, direction: int):
        self._plan.sort = [(field, direction)]
        return self

    def skip(self, n: int):
        self._plan.skip = int(n)
        return self

    def limit(self, n: int):
        self._plan.limit = int(n)
        return self

    async def to_list(self, length: Optional[int] = None) -> list[dict[str, Any]]:
        # In Mongo Motor, `to_list(length)` caps results.
        cap = length if length is not None else self._plan.limit
        if cap is not None:
            self._plan.limit = cap
        docs = await self._store._query_collection(self._collection, self._plan)
        return docs


class SupabaseAggregateCursor:
    def __init__(self, collection: str, store: "SupabaseDocumentStore", pipeline: list[dict[str, Any]]):
        self._collection = collection
        self._store = store
        self._pipeline = pipeline

    async def to_list(self, length: Optional[int] = None) -> list[dict[str, Any]]:
        return await self._store._run_aggregate(self._collection, self._pipeline, length=length)


class SupabaseCollection:
    def __init__(self, name: str, store: "SupabaseDocumentStore"):
        self._name = name
        self._store = store

    async def count_documents(self, filter_query: dict[str, Any]) -> int:
        return await self._store._count_collection(self._name, filter_query)

    async def insert_one(self, document: dict[str, Any]) -> Any:
        return await self._store._insert_one(self._name, document)

    async def insert_many(self, documents: list[dict[str, Any]]) -> Any:
        return await self._store._insert_many(self._name, documents)

    async def find_one(self, filter_query: dict[str, Any], projection: Optional[dict[str, Any]] = None, **kwargs) -> Optional[dict[str, Any]]:
        # Motor signatures: find_one(filter, projection=None, sort=None)
        sort = kwargs.get("sort")
        plan = _QueryPlan(filter=filter_query or {}, projection=projection, sort=_normalize_sort(sort), skip=0, limit=1)
        rows = await self._store._query_collection(self._name, plan)
        return rows[0] if rows else None

    def find(self, filter_query: dict[str, Any], projection: Optional[dict[str, Any]] = None):
        return SupabaseFindCursor(self._name, self._store, _QueryPlan(filter=filter_query or {}, projection=projection, sort=None))

    def aggregate(self, pipeline: list[dict[str, Any]]):
        return SupabaseAggregateCursor(self._name, self._store, pipeline)

    async def update_one(self, filter_query: dict[str, Any], update: dict[str, Any], upsert: bool = False) -> Any:
        return await self._store._update_one(self._name, filter_query, update, upsert=upsert)

    async def update_many(self, filter_query: dict[str, Any], update: dict[str, Any]) -> Any:
        return await self._store._update_many(self._name, filter_query, update)

    async def delete_one(self, filter_query: dict[str, Any]) -> Any:
        return await self._store._delete_one(self._name, filter_query)

    async def delete_many(self, filter_query: dict[str, Any]) -> Any:
        return await self._store._delete_many(self._name, filter_query)


def _normalize_sort(sort: Any) -> Optional[list[tuple[str, int]]]:
    if sort is None:
        return None
    # Motor can pass sort=[("field",-1)]
    if isinstance(sort, list):
        norm: list[tuple[str, int]] = []
        for item in sort:
            if isinstance(item, tuple) and len(item) == 2:
                norm.append((item[0], int(item[1])))
        return norm or None
    return None


class SupabaseDocumentStore:
    """
    Backing store for the Mongo-like adapter.
    """

    def __init__(self, connection_string: str, *, table_name: str = "document_store"):
        self._connection_string = connection_string
        self._table_name = table_name
        self._pool: asyncpg.pool.Pool | None = None
        self._pool_lock = asyncio.Lock()

    async def _ensure_pool(self) -> asyncpg.pool.Pool:
        if self._pool is not None:
            return self._pool
        async with self._pool_lock:
            if self._pool is not None:
                return self._pool
            if not self._connection_string:
                raise RuntimeError("SUPABASE_DB_CONNECTION_STRING is required for Supabase backend.")
            # Supabase pooler (Supavisor) does not support prepared statement caching
            self._pool = await asyncpg.create_pool(
                self._connection_string, min_size=1, max_size=5, statement_cache_size=0
            )
            return self._pool

    async def _fetch_all_docs(self, collection: str) -> list[dict[str, Any]]:
        pool = await self._ensure_pool()
        async with pool.acquire() as conn:
            rows = await conn.fetch(f"SELECT data FROM {self._table_name} WHERE collection = $1", collection)
        return [_coerce_doc(r["data"]) for r in rows]

    async def _query_collection(self, collection: str, plan: _QueryPlan) -> list[dict[str, Any]]:
        docs = await self._fetch_all_docs(collection)
        filtered = [d for d in docs if _match_expr(d, plan.filter)]

        # Sorting
        if plan.sort:
            for field, direction in reversed(plan.sort):
                reverse = direction < 0
                filtered.sort(
                    key=lambda x: (
                        _try_parse_datetime(
                            (_get_all_values_by_dotted_path(x, field)[0] if _get_all_values_by_dotted_path(x, field) else None)
                        )
                        is None,
                        _try_parse_datetime(
                            (_get_all_values_by_dotted_path(x, field)[0] if _get_all_values_by_dotted_path(x, field) else None)
                        ),
                    ),
                    reverse=reverse,
                )

        # Skip/limit
        if plan.skip:
            filtered = filtered[plan.skip :]
        if plan.limit is not None:
            filtered = filtered[: plan.limit]

        return filtered

    async def _count_collection(self, collection: str, filter_query: dict[str, Any]) -> int:
        docs = await self._fetch_all_docs(collection)
        return sum(1 for d in docs if _match_expr(d, filter_query or {}))

    async def _insert_one(self, collection: str, document: dict[str, Any]) -> Any:
        doc = dict(document or {})
        doc_id = str(doc.get("id") or uuid.uuid4())
        doc["id"] = doc_id
        now = _now_iso()
        created_at_raw = doc.get("created_at")
        created_at_ts = None
        if isinstance(created_at_raw, datetime):
            created_at_ts = created_at_raw
        elif isinstance(created_at_raw, str):
            try:
                created_at_ts = datetime.fromisoformat(created_at_raw.replace("Z", "+00:00"))
            except ValueError:
                created_at_ts = None
        pool = await self._ensure_pool()
        async with pool.acquire() as conn:
            await conn.execute(
                f"""
                INSERT INTO {self._table_name} (collection, doc_id, data, created_at, updated_at)
                VALUES ($1, $2, $3::jsonb, COALESCE($4::timestamptz, NOW()), NOW())
                ON CONFLICT (collection, doc_id)
                DO UPDATE SET data = EXCLUDED.data, updated_at = NOW()
                """,
                collection,
                doc_id,
                _jsonb(doc),
                created_at_ts,
            )
        return {"inserted_id": doc_id}

    async def _insert_many(self, collection: str, documents: list[dict[str, Any]]) -> Any:
        results = []
        for d in documents:
            res = await self._insert_one(collection, d)
            results.append(res)
        return {"inserted_count": len(results), "results": results}

    async def _update_one(self, collection: str, filter_query: dict[str, Any], update: dict[str, Any], *, upsert: bool = False) -> Any:
        docs = await self._fetch_all_docs(collection)
        matches = [d for d in docs if _match_expr(d, filter_query or {})]
        if not matches:
            if not upsert:
                return {"matched_count": 0, "modified_count": 0, "upserted_id": None}
            base = _merge_upsert_base(filter_query or {}, update or {})
            # Ensure an id exists
            if "id" not in base:
                base["id"] = str(uuid.uuid4())
            _apply_update_operators(base, update)
            await self._insert_one(collection, base)
            return {"matched_count": 0, "modified_count": 0, "upserted_id": base["id"]}

        doc = matches[0]
        original = dict(doc)
        _apply_update_operators(doc, update)
        # Persist updated doc
        doc_id = str(doc.get("id") or original.get("id") or uuid.uuid4())
        doc["id"] = doc_id
        pool = await self._ensure_pool()
        async with pool.acquire() as conn:
            await conn.execute(
                f"""
                UPDATE {self._table_name}
                SET data = $3::jsonb, updated_at = NOW()
                WHERE collection = $1 AND doc_id = $2
                """,
                collection,
                doc_id,
                _jsonb(doc),
            )
        modified = 1 if doc != original else 1
        return {"matched_count": 1, "modified_count": modified, "upserted_id": None}

    async def _update_many(self, collection: str, filter_query: dict[str, Any], update: dict[str, Any]) -> Any:
        docs = await self._fetch_all_docs(collection)
        matches = [d for d in docs if _match_expr(d, filter_query or {})]
        modified_count = 0
        for d in matches:
            original = dict(d)
            _apply_update_operators(d, update)
            doc_id = str(d.get("id") or original.get("id") or uuid.uuid4())
            d["id"] = doc_id
            pool = await self._ensure_pool()
            async with pool.acquire() as conn:
                await conn.execute(
                    f"""
                    UPDATE {self._table_name}
                    SET data = $3::jsonb, updated_at = NOW()
                    WHERE collection = $1 AND doc_id = $2
                    """,
                    collection,
                    doc_id,
                    _jsonb(d),
                )
            modified_count += 1 if d != original else 1
        return {"matched_count": len(matches), "modified_count": modified_count}

    async def _delete_one(self, collection: str, filter_query: dict[str, Any]) -> Any:
        docs = await self._fetch_all_docs(collection)
        for d in docs:
            if _match_expr(d, filter_query or {}):
                doc_id = str(d.get("id"))
                pool = await self._ensure_pool()
                async with pool.acquire() as conn:
                    await conn.execute(
                        f"DELETE FROM {self._table_name} WHERE collection = $1 AND doc_id = $2",
                        collection,
                        doc_id,
                    )
                return {"deleted_count": 1}
        return {"deleted_count": 0}

    async def _delete_many(self, collection: str, filter_query: dict[str, Any]) -> Any:
        docs = await self._fetch_all_docs(collection)
        to_delete = [d for d in docs if _match_expr(d, filter_query or {})]
        pool = await self._ensure_pool()
        async with pool.acquire() as conn:
            for d in to_delete:
                doc_id = str(d.get("id"))
                await conn.execute(
                    f"DELETE FROM {self._table_name} WHERE collection = $1 AND doc_id = $2",
                    collection,
                    doc_id,
                )
        return {"deleted_count": len(to_delete)}

    async def atomic_set_status(
        self,
        collection: str,
        doc_id: str,
        expected_status: str,
        new_status: str,
    ) -> bool:
        """
        Atomically flip a document's `status` field from expected_status to
        new_status in a single SQL UPDATE. Returns True only for the caller that
        actually performed the transition, so concurrent callers cannot both
        succeed (prevents double-processing of payments/top-ups).
        """
        pool = await self._ensure_pool()
        async with pool.acquire() as conn:
            row = await conn.fetchrow(
                f"""
                UPDATE {self._table_name}
                SET data = jsonb_set(
                        jsonb_set(data, '{{status}}', to_jsonb($3::text), true),
                        '{{completed_at}}', to_jsonb($4::text), true),
                    updated_at = NOW()
                WHERE collection = $1 AND doc_id = $2 AND data->>'status' = $5
                RETURNING doc_id
                """,
                collection,
                doc_id,
                new_status,
                _now_iso(),
                expected_status,
            )
        return row is not None

    async def atomic_balance_delta(
        self,
        collection: str,
        user_id: str,
        delta: float,
        *,
        require_non_negative: bool = False,
    ) -> Optional[float]:
        """
        Atomically add `delta` (negative to debit) to the numeric `balance` field
        of the wallet document identified by user_id, in a single SQL UPDATE.

        When require_non_negative is True the update only applies if the resulting
        balance stays >= 0, preventing overdraft/double-spend races. Returns the
        new balance, or None if no row matched (e.g. insufficient funds).
        """
        pool = await self._ensure_pool()
        guard = "AND (data->>'balance')::numeric + $3 >= 0" if require_non_negative else ""
        async with pool.acquire() as conn:
            row = await conn.fetchrow(
                f"""
                UPDATE {self._table_name}
                SET data = jsonb_set(
                        data, '{{balance}}',
                        to_jsonb(ROUND((COALESCE((data->>'balance')::numeric, 0) + $3), 2)),
                        true),
                    updated_at = NOW()
                WHERE collection = $1 AND data->>'user_id' = $2 {guard}
                RETURNING (data->>'balance')::numeric AS balance
                """,
                collection,
                user_id,
                delta,
            )
        return float(row["balance"]) if row is not None else None

    async def _run_aggregate(self, collection: str, pipeline: list[dict[str, Any]], *, length: Optional[int] = None) -> list[dict[str, Any]]:
        # Minimal aggregation engine to support this codebase's pipelines.
        # Supported stages:
        # - {$match: <filter>}
        # - {$group: {...}}
        # - {$sort: {...}}
        # - {$limit: N}
        # - {$lookup: {...}}
        # - {$unwind: {...}}
        # - {$project: {...}}
        docs = await self._fetch_all_docs(collection)
        result: list[dict[str, Any]] = docs

        for stage in pipeline:
            if "$match" in stage:
                match_filter = stage["$match"]
                result = [d for d in result if _match_expr(d, match_filter)]
            elif "$group" in stage:
                group_spec = stage["$group"]
                # Build group keys
                grouped: dict[str, tuple[Any, list[dict[str, Any]]]] = {}
                for d in result:
                    key_val = _eval_aggregate_expr(d, group_spec.get("_id"))
                    # Mongo uses None / complex objects. Convert to stable JSONish string.
                    key_str = str(key_val)
                    if key_str not in grouped:
                        grouped[key_str] = (key_val, [d])
                    else:
                        grouped[key_str][1].append(d)

                out: list[dict[str, Any]] = []
                for _key_str, (key_val, group_docs) in grouped.items():
                    row: dict[str, Any] = {"_id": key_val}
                    for out_field, expr in group_spec.items():
                        if out_field == "_id":
                            continue
                        row[out_field] = _eval_group_accumulator(group_docs, expr)
                    out.append(row)

                result = out
            elif "$sort" in stage:
                sort_spec: dict[str, Any] = stage["$sort"]
                # We support only the simple "field: direction" style used in codebase.
                for field, direction in reversed(list(sort_spec.items())):
                    reverse = int(direction) < 0
                    result.sort(
                        key=lambda x: (
                            _try_parse_datetime(
                                (_get_all_values_by_dotted_path(x, field)[0] if _get_all_values_by_dotted_path(x, field) else None)
                            )
                            is None,
                            _try_parse_datetime(
                                (_get_all_values_by_dotted_path(x, field)[0] if _get_all_values_by_dotted_path(x, field) else None)
                            ),
                        ),
                        reverse=reverse,
                    )
            elif "$limit" in stage:
                limit_n = int(stage["$limit"])
                result = result[:limit_n]
            elif "$lookup" in stage:
                lookup = stage["$lookup"]
                foreign_collection = lookup["from"]
                local_field = lookup["localField"]
                foreign_field = lookup["foreignField"]
                as_field = lookup["as"]

                foreign_docs = await self._fetch_all_docs(foreign_collection)
                index: dict[Any, list[dict[str, Any]]] = {}
                for fd in foreign_docs:
                    fvals = _get_all_values_by_dotted_path(fd, foreign_field)
                    if not fvals:
                        continue
                    val = fvals[0]
                    index.setdefault(val, []).append(fd)

                new_result: list[dict[str, Any]] = []
                for d in result:
                    lvals = _get_all_values_by_dotted_path(d, local_field)
                    lval = lvals[0] if lvals else None
                    matches = index.get(lval, [])
                    new_result.append({**d, as_field: matches})
                result = new_result
            elif "$unwind" in stage:
                unwind = stage["$unwind"]
                path = unwind["path"]
                preserve = bool(unwind.get("preserveNullAndEmptyArrays", False))
                if path.startswith("$"):
                    path = path[1:]
                unwound: list[dict[str, Any]] = []
                for d in result:
                    arr = d.get(path)
                    if isinstance(arr, list) and arr:
                        for item in arr:
                            new_doc = dict(d)
                            new_doc[path] = item
                            unwound.append(new_doc)
                    else:
                        if preserve:
                            new_doc = dict(d)
                            new_doc[path] = None
                            unwound.append(new_doc)
                result = unwound
            elif "$project" in stage:
                project_spec: dict[str, Any] = stage["$project"]
                projected: list[dict[str, Any]] = []
                for d in result:
                    out: dict[str, Any] = {}
                    # Mongo $project keeps fields set to 1, computed fields, and excludes _id when 0.
                    for k, v in project_spec.items():
                        if k == "_id":
                            continue
                        if v == 1:
                            out[k] = d.get(k)
                        elif isinstance(v, str) and v.startswith("$"):
                            out[k] = _eval_aggregate_expr(d, v)
                        else:
                            # expressions like {$ifNull: ...}, {$floor: ...}, etc.
                            if v is None:
                                out[k] = None
                            else:
                                out[k] = _eval_aggregate_expr(d, v)
                    # Handle explicit inclusion of _id: 0 means drop _id
                    if project_spec.get("_id") == 1:
                        out["_id"] = d.get("_id")
                    projected.append(out)
                result = projected
            else:
                raise RuntimeError(f"Unsupported aggregate stage: {stage}")

        if length is not None:
            result = result[:length]
        return result


def _safe_literal_eval_str(key_str: str, original_id_spec: Any) -> Any:
    # Legacy helper (no longer used after group stage was fixed to preserve key_val).
    return key_str


def _eval_aggregate_expr(document: dict[str, Any], expr: Any) -> Any:
    if expr is None:
        return None

    # Field reference: "$field"
    if isinstance(expr, str) and expr.startswith("$"):
        field = expr[1:]
        values = _get_all_values_by_dotted_path(document, field)
        return values[0] if values else None

    # Complex expression: {"$ifNull": [expr, default]}
    if isinstance(expr, dict) and "$ifNull" in expr:
        args = expr["$ifNull"]
        if len(args) != 2:
            raise RuntimeError("$ifNull expects 2 arguments")
        left = _eval_aggregate_expr(document, args[0])
        right = _eval_aggregate_expr(document, args[1])
        return right if left is None else left

    # Substrings: {"$substr": [expr, start, length]}
    if isinstance(expr, dict) and "$substr" in expr:
        args = expr["$substr"]
        s = _eval_aggregate_expr(document, args[0])
        start = int(args[1])
        length = int(args[2])
        if s is None:
            return None
        return str(s)[start : start + length]

    # Divide: {"$divide": [a, b]}
    if isinstance(expr, dict) and "$divide" in expr:
        a = _eval_aggregate_expr(document, expr["$divide"][0])
        b = _eval_aggregate_expr(document, expr["$divide"][1])
        if a is None or b in (None, 0):
            return 0
        return float(a) / float(b)

    # Floor: {"$floor": expr}
    if isinstance(expr, dict) and "$floor" in expr:
        inner = _eval_aggregate_expr(document, expr["$floor"])
        return int(float(inner or 0) // 1)

    # Constant / object keys in $group _id
    if isinstance(expr, dict):
        # Object mapping for compound group keys
        return {k: _eval_aggregate_expr(document, v) for k, v in expr.items()}

    return expr


def _eval_group_accumulator(group_docs: list[dict[str, Any]], accumulator_spec: Any) -> Any:
    """
    Evaluate group accumulator expressions.

    Supported accumulator specs in this codebase:
    - {"$sum": <expr>}
    - {"$avg": <expr>}
    """
    if not isinstance(accumulator_spec, dict) or len(accumulator_spec) != 1:
        raise RuntimeError(f"Unsupported accumulator spec: {accumulator_spec}")

    if "$sum" in accumulator_spec:
        expr = accumulator_spec["$sum"]
        total = 0.0
        for d in group_docs:
            v = _eval_aggregate_expr(d, expr)
            if v is None:
                v = 0
            total += float(v)
        # If everything is int-ish, leave as float - calling code rounds anyway.
        return total

    if "$avg" in accumulator_spec:
        expr = accumulator_spec["$avg"]
        values: list[float] = []
        for d in group_docs:
            v = _eval_aggregate_expr(d, expr)
            if v is None:
                continue
            values.append(float(v))
        return sum(values) / len(values) if values else 0.0

    raise RuntimeError(f"Unsupported accumulator operator: {accumulator_spec}")


class MongoLikeDB:
    """
    Exposes `db.<collection>` objects with Mongo-like async APIs.
    """

    def __init__(self, store: SupabaseDocumentStore):
        self._store = store
        self._collections: dict[str, SupabaseCollection] = {}

    async def atomic_set_status(self, collection: str, doc_id: str, expected_status: str, new_status: str) -> bool:
        return await self._store.atomic_set_status(collection, doc_id, expected_status, new_status)

    async def atomic_balance_delta(
        self, collection: str, user_id: str, delta: float, *, require_non_negative: bool = False
    ) -> Optional[float]:
        return await self._store.atomic_balance_delta(
            collection, user_id, delta, require_non_negative=require_non_negative
        )

    def __getattr__(self, item: str) -> SupabaseCollection:
        if item not in self._collections:
            self._collections[item] = SupabaseCollection(item, self._store)
        return self._collections[item]

