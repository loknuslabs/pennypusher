#!/bin/sh
# Where the real image has its health check, which Kubernetes runs.
case "${SERVICE_ROLE:-api}" in worker | beat) exit 0 ;; esac
exec wget -q -O /dev/null http://127.0.0.1:8000/api/health/live
