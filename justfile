set shell := ["bash", "-euo", "pipefail", "-c"]

default:
    @just --list

# Initialize the MoonBit registry and install Git hooks
install:
    moon update
    uvx --isolated prek install --prepare-hooks

# Format sources
format:
    just --fmt --unstable
    moon fmt

# Run the repository gate
check:
    uvx --isolated prek run --all-files

# Build all workspace modules and the native executable
build:
    moon build --target native --deny-warn

# Run behavior tests
test:
    moon test --target native

# Check Spore static and dynamic references, seeded comparisons, reduction and replay
test-spore:
    #!/usr/bin/env bash
    set -euo pipefail
    compiler="${SPORE:?set SPORE to a trusted compiler path}"
    mkdir -p runs
    root=$(mktemp -d "$PWD/runs/spore-XXXXXXXX")
    moon build modules/cli/src/examples/spore --target native --deny-warn --output-json > "$root/build.jsonl"
    tool=$(jq -er 'select(."$message_type" == "artifact" and .package == "zrr1999/moonsmith/examples/spore") | .path' "$root/build.jsonl")
    "$tool" "$compiler" static cases cases/spore-static "$root" | tee "$root/static.jsonl"
    "$tool" "$compiler" static sample 0 6 "$root" | tee "$root/evidence.jsonl"
    negative=$(jq -esr 'select(length == 6) | .[2] | select(.expect_accept == false and .complete) | .case' "$root/evidence.jsonl")
    "$tool" "$compiler" static replay "$negative" | tee "$root/static-replay.jsonl"
    "$tool" "$compiler" regress cases/spore "$root" | tee "$root/fixed.jsonl"
    "$tool" "$compiler" regress cases/spore-patterns "$root" | tee "$root/patterns.jsonl"
    "$tool" "$compiler" sample 0 12 48 "$root" spore-guards-v1 | tee "$root/guards.jsonl"
    # Both backends could agree on a misprinted guard or operator.
    for example in 0:-3 6:-126 7:7 11:-1; do
      attempt=$(jq -esr --argjson seed "${example%:*}" 'select(length == 12) | .[$seed].attempt' "$root/guards.jsonl")
      jq -e --arg expected "${example#*:}"$'\n' '
        [.observations[] | select(.phase == "Execute") | .output.stdout] == [$expected, $expected]
      ' "$attempt/attempt.json" >/dev/null
    done
    "$tool" "$compiler" sample 0 8 48 "$root" | tee "$root/generated.jsonl"
    first=$(jq -esr 'select(length == 8) | .[0].case' "$root/generated.jsonl")
    "$tool" "$compiler" replay "$first" | tee "$root/replay.jsonl"
    result=0
    "$tool" "$compiler" inject 0 48 "$root" > "$root/injected.json" || result=$?
    test "$result" -eq 2
    original=$(jq -er 'select(.injected) | .attempt' "$root/injected.json")
    "$tool" "$compiler" reduce "$original" 16 | tee "$root/reduction.json"
    confirmed=$(jq -er 'select(.best_cost.nodes < .original_cost.nodes and .confirmation == "Preserved") | .confirmation_attempt' "$root/reduction.json")
    result=0
    "$tool" "$compiler" replay "$confirmed" > "$root/confirmed-replay.json" || result=$?
    test "$result" -eq 2

# Build the historical compiler checks with the development toolchain
build-historical:
    mkdir -p .artifacts/historical-bin
    moon build modules/cli/src/examples/historical --target native --deny-warn --output-json > .artifacts/historical-build.jsonl
    cp "$(jq -er 'select(."$message_type" == "artifact" and .package == "zrr1999/moonsmith/examples/historical") | .path' .artifacts/historical-build.jsonl)" .artifacts/historical-bin/historical
    moon install ./modules/cli/src/cmd/moonsmith --bin .artifacts/historical-bin

# Reject the development compiler before any historical case is generated
test-historical-guard:
    #!/usr/bin/env bash
    set -euo pipefail
    if .artifacts/historical-bin/historical > .artifacts/historical-rejection.log 2> .artifacts/historical-rejection.err; then
      cat .artifacts/historical-rejection.log
      exit 1
    fi
    grep -F 'historical validation requires MoonBit 0.10.14+7d59c7ec9' .artifacts/historical-rejection.err

# Run the prebuilt checks with MoonBit 0.10.14+7d59c7ec9 on PATH
test-historical:
    #!/usr/bin/env bash
    set -euo pipefail
    .artifacts/historical-bin/historical "${COMPILER_HOME:-}"
    cli_exit=0
    .artifacts/historical-bin/moonsmith run --set seed_start=1272 \
      --set reduction.candidate_limit=0 \
      --set 'output.directory="runs/historical-cli"' || cli_exit=$?
    test "$cli_exit" -eq 3

# Run the built MoonSmith against a selected moon installation.
test-compiler:
    #!/usr/bin/env bash
    set -euo pipefail
    compiler_home="${COMPILER_HOME:?compiler directory is required}"
    output="${COMPILER_OUTPUT:-runs/compiler}"
    "$compiler_home/bin/moon" version --all
    result=0
    .artifacts/historical-bin/moonsmith run --set seed_start=1272 --set sample_count=1 \
      --set "execution.toolchains=[\"$compiler_home\"]" \
      --set 'execution.configurations=["native-debug","native-release","wasm-gc-debug","wasm-debug","js-debug"]' \
      --set "output.directory=\"$output\"" || result=$?
    test "$result" -eq 0 || test "$result" -eq 2 || test "$result" -eq 3

# Measure all workspace tests with the pinned MoonBit coverage reporter
coverage:
    mkdir -p .artifacts/quality
    moon coverage clean
    moon test --target native --enable-coverage
    moon run modules/cli/src/examples/reduction --target native --enable-coverage --deny-warn | tee _build/moonbit_coverage_demo.txt
    moon coverage report -f cobertura -o .artifacts/quality/coverage.xml
    moon coverage report -f summary > .artifacts/quality/coverage-summary.txt

# Measure generation and reduction on fixed seeds using the native benchmark runner
benchmark:
    mkdir -p .artifacts/quality
    moon bench modules/moonbit/src --target native --release --deny-warn 2>&1 | tee .artifacts/quality/benchmarks.log

# Build the documentation site, or preview it with `just docs serve`
docs +args="build":
    uv run --project tools/moonbit-lexer --group docs --no-build --locked zensical {{ args }}
