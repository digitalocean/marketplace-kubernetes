#!/bin/sh
set -eu

# Retain the StatefulSet PVCs and nightingale-db-credentials for reinstall.
helm uninstall nightingale --namespace nightingale --wait
