#!/bin/sh
set -eu
COPYFILE_DISABLE=1 tar --exclude='.DS_Store' --exclude='._*' -czf overlay.tar.gz -C overlay usr
echo "Built overlay.tar.gz"
