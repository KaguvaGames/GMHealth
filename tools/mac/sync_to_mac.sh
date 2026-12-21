#!/bin/bash
# Copies the repo (no build outputs) from this laptop to the Mac mini (~/Github/GMHealth).
set -e
cd "$(dirname "$0")/../../.."
tar cf - --exclude=out --exclude='_work*' --exclude=.git GMHealth \
  | ssh -o BatchMode=yes ${MAC_HOST:-macmini} 'mkdir -p ~/Github && cd ~/Github && rm -rf GMHealth && tar xmf -'
