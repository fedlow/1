#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

remote_root_script ISP "$ROOT_DIR/module2/isp.sh"
remote_root_script HQ-RTR "$ROOT_DIR/module2/hq-rtr.sh"
remote_root_script HQ-SRV "$ROOT_DIR/module2/hq-srv.sh"
remote_root_script BR-RTR "$ROOT_DIR/module2/br-rtr.sh"
remote_root_script BR-SRV "$ROOT_DIR/module2/br-srv.sh"
bash "$ROOT_DIR/module2/hq-cli.sh"
bash "$ROOT_DIR/module2/ansible.sh"
