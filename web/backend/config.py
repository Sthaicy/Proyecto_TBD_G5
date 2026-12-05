"""Configuración local; las variables del proceso tienen prioridad sobre web/.env."""
from pathlib import Path
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parent.parent / '.env', override=False)
