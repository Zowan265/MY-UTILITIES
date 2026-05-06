"""
Flutter File Serving Routes
"""
from pathlib import Path
from fastapi import APIRouter, HTTPException
from fastapi.responses import PlainTextResponse

router = APIRouter(tags=["Flutter"])


@router.get("/flutter/{file_path:path}")
async def get_flutter_file(file_path: str):
    """Serve Flutter source files for download"""
    allowed_extensions = ['.dart', '.yaml', '.yml', '.md', '.ps1']
    if not any(file_path.endswith(ext) for ext in allowed_extensions):
        raise HTTPException(status_code=400, detail="Invalid file type")
    
    flutter_base = Path(__file__).parent.parent.parent / "flutter"
    full_path = flutter_base / file_path
    
    try:
        full_path = full_path.resolve()
        if not str(full_path).startswith(str(flutter_base.resolve())):
            raise HTTPException(status_code=403, detail="Access denied")
    except:
        raise HTTPException(status_code=404, detail="File not found")
    
    if full_path.exists() and full_path.is_file():
        return PlainTextResponse(
            content=full_path.read_text(encoding='utf-8'),
            media_type="text/plain",
            headers={"Content-Disposition": f"attachment; filename={full_path.name}"}
        )
    raise HTTPException(status_code=404, detail="File not found")


@router.get("/flutter-files")
async def list_flutter_files():
    """List all Flutter source files"""
    flutter_base = Path(__file__).parent.parent.parent / "flutter"
    files = []
    
    for ext in ['*.dart', '*.yaml', '*.md', '*.ps1']:
        for f in flutter_base.rglob(ext):
            rel_path = f.relative_to(flutter_base)
            files.append(str(rel_path))
    
    return {"files": sorted(files)}
