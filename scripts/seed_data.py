#!/usr/bin/env python3
"""
seed_data.py — Genera datos sintéticos para probar el bot de gobierno de datos.

Crea:
  - Filas en tablas BigQuery (transactions, users_pii, orders, payments)
  - Estado inicial en Firestore (proyectos sin auditar)
  - Objetos en GCS con datos simulados
  - Simula findings previos en BQ para probar el diff tracking

Uso:
    pip install -r requirements.txt
    python seed_data.py --project MI_PROYECTO --region us-central1
"""
from __future__ import annotations

import argparse
import json
import random
import string
import uuid
from datetime import datetime, timezone, timedelta

from google.cloud import bigquery, firestore, storage

# ── Helpers ───────────────────────────────────────────────────────────────────

def random_str(n=8) -> str:
    return "".join(random.choices(string.ascii_lowercase, k=n))

def random_date(days_back=365) -> datetime:
    return datetime.now(timezone.utc) - timedelta(days=random.randint(0, days_back))

def random_rut() -> str:
    n = random.randint(10_000_000, 25_000_000)
    return f"{n}-{random.randint(0,9)}"

def random_card() -> str:
    return f"4{random.randint(100,999)}-{random.randint(1000,9999)}-{random.randint(1000,9999)}-{random.randint(1000,9999)}"

STATUSES   = ["completed", "pending", "failed", "refunded"]
METHODS    = ["credit_card", "debit_card", "bank_transfer", "paypal"]
CURRENCIES = ["CLP", "USD", "EUR"]
DOMAINS    = ["gmail.com", "hotmail.com", "empresa.cl", "outlook.com"]

# ── BigQuery seed ─────────────────────────────────────────────────────────────

def seed_transactions(bq: bigquery.Client, project_id: str, n: int = 500) -> None:
    """Inserta transacciones de prueba (sin PII directo, pero con user_id linkeable)."""
    print(f"  Insertando {n} transacciones en test_data_raw.transactions...")
    rows = [
        {
            "transaction_id": str(uuid.uuid4()),
            "user_id":        str(uuid.uuid4())[:8],
            "amount":         round(random.uniform(1_000, 5_000_000), 2),
            "currency":       random.choice(CURRENCIES),
            "created_at":     random_date(90).isoformat(),
            "status":         random.choice(STATUSES),
        }
        for _ in range(n)
    ]
    table = bq.get_table(f"{project_id}.test_data_raw.transactions")
    errors = bq.insert_rows_json(table, rows)
    if errors:
        print(f"    ⚠️  Errores: {errors[:2]}")
    else:
        print(f"    ✅ {n} filas insertadas")


def seed_users_pii(bq: bigquery.Client, project_id: str, n: int = 200) -> None:
    """Inserta usuarios con PII real simulada — para que DLP los detecte."""
    print(f"  Insertando {n} usuarios PII en test_data_raw.users_pii...")
    first_names = ["María", "Juan", "Catalina", "Diego", "Valentina", "Andrés", "Sofía", "Carlos"]
    last_names  = ["González", "Martínez", "Rodríguez", "López", "García", "Pérez", "Soto"]
    rows = [
        {
            "user_id":     str(uuid.uuid4())[:8],
            "full_name":   f"{random.choice(first_names)} {random.choice(last_names)}",
            "email":       f"{random_str(7)}@{random.choice(DOMAINS)}",
            "phone":       f"+569{random.randint(10_000_000, 99_999_999)}",
            "rut":         random_rut(),
            "birth_date":  (datetime.now() - timedelta(days=random.randint(6570, 25550))).date().isoformat(),
            "address":     f"Av. {random.choice(['Providencia', 'Las Condes', 'Vitacura'])} {random.randint(100, 9999)}",
            "credit_card": random_card(),  # PII sensible intencional
        }
        for _ in range(n)
    ]
    table = bq.get_table(f"{project_id}.test_data_raw.users_pii")
    errors = bq.insert_rows_json(table, rows)
    if errors:
        print(f"    ⚠️  Errores: {errors[:2]}")
    else:
        print(f"    ✅ {n} filas insertadas (con PII para triggear DLP)")


def seed_orders(bq: bigquery.Client, project_id: str, n: int = 300) -> None:
    """Inserta órdenes de prueba en customer_data.orders."""
    print(f"  Insertando {n} órdenes en customer_data.orders...")
    rows = [
        {
            "order_id":    str(uuid.uuid4()),
            "customer_id": str(uuid.uuid4())[:8],
            "total":       round(random.uniform(5_000, 2_000_000), 2),
            "ordered_at":  random_date(180).isoformat(),
            "shipped_at":  (random_date(170)).isoformat() if random.random() > 0.3 else None,
            "status":      random.choice(STATUSES),
        }
        for _ in range(n)
    ]
    table = bq.get_table(f"{project_id}.customer_data.orders")
    errors = bq.insert_rows_json(table, rows)
    if errors:
        print(f"    ⚠️  Errores: {errors[:2]}")
    else:
        print(f"    ✅ {n} filas insertadas")


def seed_payments(bq: bigquery.Client, project_id: str, n: int = 300) -> None:
    """Inserta pagos con números de tarjeta — PII para DLP."""
    print(f"  Insertando {n} pagos en customer_data.payments...")
    rows = [
        {
            "payment_id":   str(uuid.uuid4()),
            "order_id":     str(uuid.uuid4()),
            "method":       random.choice(METHODS),
            "card_number":  random_card() if random.random() > 0.4 else None,
            "amount":       round(random.uniform(5_000, 2_000_000), 2),
            "processed_at": random_date(180).isoformat(),
        }
        for _ in range(n)
    ]
    table = bq.get_table(f"{project_id}.customer_data.payments")
    errors = bq.insert_rows_json(table, rows)
    if errors:
        print(f"    ⚠️  Errores: {errors[:2]}")
    else:
        print(f"    ✅ {n} filas insertadas (con card_number para triggear DLP)")


# ── Firestore seed ────────────────────────────────────────────────────────────

def seed_firestore(db: firestore.Client, project_id: str) -> None:
    """Crea estado inicial del bot en Firestore (proyecto sin auditar)."""
    print(f"  Creando estado inicial en Firestore para proyecto {project_id}...")
    doc_ref = db.collection("governance_bot").document("projects").collection("state").document(project_id)
    doc_ref.set({
        "project_id":   project_id,
        "last_run":     None,
        "scores":       {},
        "open_findings": [],
        "created_at":   datetime.now(timezone.utc).isoformat(),
        "status":       "never_audited",
        "notes":        "Estado inicial — proyecto nunca auditado. Datos sintéticos de prueba cargados.",
    })
    print(f"    ✅ Estado inicial creado")


# ── GCS seed ──────────────────────────────────────────────────────────────────

def seed_gcs(gcs: storage.Client, project_id: str) -> None:
    """Sube archivos de prueba a los buckets de test."""
    print(f"  Subiendo archivos de prueba a GCS...")
    buckets_objects = [
        (f"{project_id}-test-landing",  "raw/data_2026_01.csv", "id,nombre,email\n1,Test User,test@example.com\n"),
        (f"{project_id}-test-landing",  "raw/data_2026_02.csv", "id,nombre,email\n2,Otro User,otro@gmail.com\n"),
        (f"{project_id}-test-exports",  "exports/clientes_20260101.csv", "rut,nombre,telefono\n12345678-9,Cliente Test,+56912345678\n"),
        (f"{project_id}-test-exports",  "exports/tarjetas_20260101.csv", "pan,cvv\n4111111111111111,123\n"),
    ]
    for bucket_name, path, content in buckets_objects:
        try:
            bucket = gcs.bucket(bucket_name)
            blob = bucket.blob(path)
            blob.upload_from_string(content, content_type="text/csv")
            print(f"    ✅ gs://{bucket_name}/{path}")
        except Exception as e:
            print(f"    ⚠️  {bucket_name}/{path}: {e}")


# ── Main ──────────────────────────────────────────────────────────────────────

def main() -> None:
    parser = argparse.ArgumentParser(description="Seed de datos sintéticos para governance-bot-gcp")
    parser.add_argument("--project", required=True,  help="GCP project ID")
    parser.add_argument("--region",  default="us-central1")
    parser.add_argument("--rows",    type=int, default=500, help="Filas de transacciones a insertar")
    args = parser.parse_args()

    print(f"\n🌱 Iniciando seed de datos sintéticos para proyecto: {args.project}\n")

    bq_client  = bigquery.Client(project=args.project)
    fs_client  = firestore.Client(project=args.project)
    gcs_client = storage.Client(project=args.project)

    print("📊 BigQuery:")
    seed_transactions(bq_client, args.project, args.rows)
    seed_users_pii(bq_client, args.project, min(args.rows // 2, 200))
    seed_orders(bq_client, args.project, min(args.rows // 2, 300))
    seed_payments(bq_client, args.project, min(args.rows // 2, 300))

    print("\n🔥 Firestore:")
    seed_firestore(fs_client, args.project)

    print("\n🪣 Cloud Storage:")
    seed_gcs(gcs_client, args.project)

    print(f"""
✅ Seed completado.

Recursos con problemas de gobierno intencionales creados:
  📌 IAM:     SA 'test-overprivileged-sa' con roles/editor
  📌 DLP:     Tablas users_pii y payments con datos sensibles (RUT, tarjetas, email)
  📌 BQ:      Datasets sin labels ni descripción
  📌 KMS:     Buckets sin CMEK configurado
  📌 Catalog: Tablas sin tags de clasificación en Data Catalog

Ahora corre el bot contra el proyecto {args.project}:
  TARGET_PROJECTS={args.project} python -m agent.main
""")

if __name__ == "__main__":
    main()
