#!/usr/bin/env bash
set -o errexit

pip install --upgrade pip
pip install -r requirements.txt

python manage.py collectstatic --no-input
python manage.py migrate --no-input

if [ "${SEED_DEMO_DATA:-false}" = "true" ]; then
  python manage.py seed_partzzo
fi
