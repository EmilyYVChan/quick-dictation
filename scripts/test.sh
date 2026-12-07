#!/usr/bin/env bash
# Run the test suite. The Command Line Tools' Swift Build backend sometimes resolves
# macro plugins without TestingMacros ("plugin for module 'TestingMacros' not found"),
# failing ~50% of clean builds. Loading the plugin library explicitly fixes it (6/6).
set -euo pipefail
cd "$(dirname "$0")/.."
exec swift test -Xswiftc -load-plugin-library \
  -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib "$@"
