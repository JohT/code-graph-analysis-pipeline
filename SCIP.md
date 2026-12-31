# SCIP-Based Multi-Language Analysis

The pipeline supports multi-language static code analysis via [SCIP](https://github.com/sourcegraph/scip) (Semantic Code Intelligence Protocol). SCIP enables type graph analysis for languages beyond Java and TypeScript, including Go, Rust, C++, Ruby, Python, and C#.

## Supported Languages

| Language   | SCIP Indexer                                                                 |
|------------|------------------------------------------------------------------------------|
| Java       | [scip-java](https://github.com/sourcegraph/scip-java)                        |
| TypeScript | [@sourcegraph/scip-typescript](https://www.npmjs.com/package/@sourcegraph/scip-typescript) |
| Go         | [scip-go](https://github.com/sourcegraph/scip-go)                            |
| Rust       | [rust-analyzer](https://rust-analyzer.github.io/)                            |
| C++        | [scip-clang](https://github.com/sourcegraph/scip-clang)                      |
| Ruby       | [scip-ruby](https://github.com/sourcegraph/scip-ruby)                        |
| Python     | [scip-python](https://github.com/sourcegraph/scip-python)                    |
| C#         | [scip-dotnet](https://github.com/sourcegraph/scip-dotnet)                    |

## How It Works

1. You generate a SCIP index **outside the pipeline** (see workflow below).
2. You place the `.scip.json` file(s) in the `indices/` directory of your analysis workspace.
3. `analyze.sh` detects the files automatically and imports them into the graph database before running reports. Neo4j is the default. [Relate](#lightweight-analysis-with-relate) is a lightweight alternative.

The pipeline creates `:SCIP:SemanticCodeIndexInternalType`, `:SCIP:SemanticCodeIndexFunction`, `:SCIP:SemanticCodeIndexVariable`, `:SCIP:SemanticCodeIndexField`, and `:SCIP:SemanticCodeIndexExternalType` nodes with `DEPENDS_ON` relationships. Module-level functions (TypeScript, Go, Python), module-level variables and constants, and class or interface fields are extracted as `:SCIP:SemanticCodeIndexFunction`, `:SCIP:SemanticCodeIndexVariable`, and `:SCIP:SemanticCodeIndexField` nodes alongside types and contribute to the same module dependency graph. Types, functions, variables, and fields share the `:SemanticCodeIndexInternalSymbol` unified label, compatible with archetype, cyclic dependency, and external dependency analyses.

## Symbol Classification

The pipeline classifies SCIP symbols by their Kind number and maps each to a Neo4j label. This enables fine-grained analysis of different symbol categories (constructors, properties, getters, etc.) across all supported languages. For a complete reference of SCIP Kind numbers, names, and their Neo4j label mappings, see [domains/scip-index-import/SCIP_KIND_MAPPING_REFERENCE.md](domains/scip-index-import/SCIP_KIND_MAPPING_REFERENCE.md).

## User Workflow

### Prerequisites

- [scip CLI](https://github.com/scip-code/scip/releases). Required for JSON conversion (see install instructions below)
- Language-specific SCIP indexer (see table above)

### Step-by-Step

```shell
# 1. Install the scip CLI (used to convert binary SCIP to JSON)
#    Download from: https://github.com/scip-code/scip/releases
#    Or use the helper script from the domain (installs to analysis workspace by default):
domains/scip-index-import/examples/installScipCli.sh

# 2. Install a language-specific SCIP indexer
#    TypeScript example:
npm install --save-dev @sourcegraph/scip-typescript

# 3. Generate the binary SCIP index (in your project directory)
./node_modules/.bin/scip-typescript index
#    → produces: index.scip

# 4. Convert the binary index to JSON
scip print --json index.scip > index.scip.json

# 5. Initialize your analysis workspace (if not already done)
./init.sh my-project

# 6. Place the JSON index in the indices/ directory
cp index.scip.json temp/my-project/indices/my-project.scip.json

# 7. Run the pipeline — SCIP import runs automatically
cd temp/my-project
./analyze.sh
```

### TypeScript Full Example

The repository ships with a ready-to-use example for analyzing react-router via SCIP:

```shell
# Requires: Node.js 18+, pnpm, curl, jq, NEO4J_INITIAL_PASSWORD
export NEO4J_INITIAL_PASSWORD=your-password
./scripts/examples/analyzeReactRouterScip.sh
```

This script downloads react-router, generates a SCIP index, converts it to JSON, and runs the full pipeline.

### Java Full Example (experimental)

The repository ships with scripts to index AxonFramework using scip-java (pure SCIP, no jQAssistant):

```shell
# 1. Install the scip CLI
domains/scip-index-import/examples/installScipCli.sh

# 2. Install scip-java (requires Java 11+ and curl)
domains/scip-index-import/examples/installScipJava.sh

# 3. Clone AxonFramework source (or point PROJECT_ROOT at an existing clone)
git clone --branch axon-5.1.1 --single-branch \
  https://github.com/AxonFramework/AxonFramework.git ./axonframework-source

# 4. Generate per-module SCIP indices (outputs to axonframework-source/target/scip-indices-per-module/)
export PROJECT_ROOT="$(pwd)/axonframework-source"
domains/scip-index-import/examples/createAxonFrameworkScipIndices.sh

# 5. Copy indices to your analysis workspace
cp axonframework-source/target/scip-indices-per-module/*.scip.json \
   temp/my-axon-analysis/indices/

# 6. Run the pipeline
cd temp/my-axon-analysis
./../../scripts/analysis/analyze.sh --skip-jqassistant
```

See [`.github/workflows/internal-scip-java-code-example.yml`](.github/workflows/internal-scip-java-code-example.yml) for the CI workflow that runs this end-to-end.

**Note on scip-java versions:** Version 0.12.3 uses the `com.sourcegraph:scip-java_2.13` Coursier artifact.
Version 0.13.x changed to `org.scip-code:scip-java` and introduced a Coursier bash wrapper bug on Linux.
Do not upgrade `SCIP_JAVA_VERSION` without verifying the bug is resolved.

## Lightweight Analysis with Relate

[Relate](https://relatedb.ai) is a file-based graph database that runs without a Java Virtual Machine (experimental support). Use it to analyze SCIP indices without setting up Neo4j:

```shell
analyze.sh --graph-database Relate --report Csv
```

Relate supports only the `cross-file` import mode. Analyses that need Neo4j Graph Data Science or APOC are skipped. See [domains/relate-management/README.md](./domains/relate-management/README.md) for details.

## Multiple Index Files

Place multiple `.scip.json` files in `indices/` to import several codebases at once:

```text
temp/my-project/indices/
  service-a.scip.json
  service-b.scip.json
  shared-lib.scip.json
```

The pipeline merges them automatically: node symbols are deduplicated; edge reference counts from the same symbol pair are summed.

## Environment Variables

| Variable            | Default      | Description                                                                                   |
|---------------------|--------------|-----------------------------------------------------------------------------------------------|
| `INDICES_DIRECTORY` | `indices`    | Directory containing `*.scip.json` files for import                                           |
| `SCIP_IMPORT_MODE`  | `cross-file` | Extraction strategy. `cross-file` captures all symbol kinds that cross file boundaries (default, recommended). `kind-level` filters by SCIP kind numbers (legacy mode, deprecated in v6, to be removed in v7). |

## Import Modes

The pipeline supports two extraction strategies, controlled by `SCIP_IMPORT_MODE`. The `cross-file` mode is the default and recommended choice. The `kind-level` mode is deprecated as of v6 and will be removed in v7.

### cross-file (default)

Filters symbols by occurrence-based cross-file reference detection. A symbol is included only if it is referenced from at least one file other than its definition file. All symbol kinds are captured automatically. No manual kind-number mapping is needed when new languages or kinds are added. This is the recommended mode for all new analyses.

### kind-level (legacy, deprecated)

> **Deprecated in v6. Will be removed in v7.** Switch to `cross-file` mode for more complete and accurate symbol analysis.

Filters symbols by hardcoded SCIP kind numbers (7=Class, 17=Function, 21=Interface, etc.). Produces separate node files for types, functions, variables, and fields. Use this mode only for compatibility with existing analyses during migration to `cross-file` mode.

To use kind-level mode, set the environment variable before running `analyze.sh`:

```shell
SCIP_IMPORT_MODE=kind-level analyze.sh --keep-running
```

What changes in cross-file mode:

- Internal symbols use `:SemanticCodeIndexInternalSymbol` as the primary label at import time. Kind-specific labels (`:SemanticCodeIndexInternalType`, `:SemanticCodeIndexFunction`, etc.) are added during enrichment.
- External symbols use `:SemanticCodeIndexExternalSymbol` as the primary label at import time. `:SemanticCodeIndexExternalType` is added during enrichment.
- Output CSVs: `scip_symbol_nodes.csv`, `scip_external_symbol_nodes.csv`, `scip_symbol_edges.csv` instead of the kind-split files.
- Symbols that are only used within a single file are excluded. This reduces noise from private helper functions that have no external callers.

Queries using `:SemanticCodeIndexInternalSymbol`, `:SemanticCodeIndexInternalType`, `:SemanticCodeIndexExternalType`, or `:DEPENDS_ON` work in both modes after the full enrichment pipeline runs.

For a complete reference of SCIP kind mappings to Neo4j labels, see [domains/scip-index-import/SCIP_KIND_MAPPING_REFERENCE.md](domains/scip-index-import/SCIP_KIND_MAPPING_REFERENCE.md).

## Validation

The pipeline validates `indices/` on startup:

- **Non-JSON files** (e.g. binary `.scip` files) cause an immediate error with instructions.
- **No `*.scip.json` files + no `artifacts/` + no `source/`** → pipeline exits with "nothing to analyze".

If you pass a binary `.scip` file by mistake, convert it first:

```shell
scip print --json index.scip > index.scip.json
```

## Performance

This section applies to Neo4j. For the **initial import** (empty database), the pipeline uses `neo4j-admin database import full` **before Neo4j starts** when all conditions are met (Neo4j v5+, `neo4j-admin` executable, indices changed). This writes the native store format directly. Measurably faster than LOAD CSV for large indices.

The pipeline automatically:

- Stops Neo4j if it's running (required for admin import)
- Performs a fast `neo4j-admin database import full` import
- Falls back gracefully to LOAD CSV if any issues occur
- Uses Cypher-based cleanup (not filesystem manipulation) for any data re-import

On repeat runs (unchanged index) or when the fast path fails, the regular LOAD CSV path runs as a fallback.

See [domains/scip-index-import/README.md](domains/scip-index-import/README.md#fast-import-via-neo4j-admin) for full details.

## Known Limitations

### SCIP-Java Only Captures Explicit Type References

**Limitation**: SCIP-Java (and other SCIP indexers) only captures **explicit type references** in source code. This means:

- ✅ **Captured**: Direct method calls, field access, type annotations, inheritance declarations

  ```java
  MyClass obj = new MyClass();           // ✅ captured
  obj.method();                          // ✅ captured
  List<String> list;                     // ✅ captured
  class Child extends Parent { }         // ✅ captured
  ```

- ❌ **Not captured**: Implicit or compiler-generated references
  - Inner class access to outer class members (implicit `this` binding)
  - Javadoc `@link` or `@see` tags (documentation references)
  - Reflection-based references
  - Metaprogramming constructs

### Inner Class Dependencies Are Incomplete

**Impact**: Non-static inner classes do not record dependencies on their enclosing class, even though they have implicit access to all private members at runtime.

**Example**:

```java
class Coordinator {
    private EventSource eventSource;
    private TokenStore tokenStore;
    
    // Inner class can access all Coordinator private members implicitly
    private class CoordinationTask implements Runnable {
        public void run() {
            eventSource.getEvents();      // Implicit access via compiler-generated Coordinator.this
            tokenStore.store(token);      // Not visible as explicit reference in SCIP
        }
    }
}
```

In the SCIP index:

- ✅ `Coordinator → CoordinationTask` edge exists (explicit instantiation)
- ❌ `CoordinationTask → Coordinator` edge **missing** (implicit dependency not recorded)

**Implications**:

- Dependency graphs are incomplete for nested class structures
- Cycle detection may miss cycles that involve inner classes
- Architecture analysis may undercount dependencies in codebases with heavy use of inner classes

**Workaround**: Consider refactoring inner classes to package-private or public top-level classes if dependency tracking is critical for your analysis.

### Anonymous Inner Class Names won't necessarily match between Java and SCIP

**Limitation**: Anonymous inner classes in Java are assigned names like `OuterClass$1`, `OuterClass$2`, etc. However, SCIP is imported as `OuterClass$anonymous0`, `OuterClass$anonymous1`, etc., with no guaranteed matching numbers.

**Impact**: Dependencies involving anonymous inner classes may appear missing in SCIP data when trying to match by name between Java and SCIP.

**Workaround**: There is no reliable workaround other than being aware of this limitation when analyzing dependencies involving anonymous inner classes.

### JavaDoc References

**Limitation**: References in Javadoc comments using `@link` or `@see` tags are not captured as dependencies in SCIP.

**Impact**: Dependencies that are only mentioned in documentation may appear missing in SCIP data.

**Workaround**: There is no direct workaround; consider adding explicit code references if tracking these dependencies is important.

### Generic Type Parameters and Type Annotations

**Limitation**: Type references in generic type parameters and certain type annotations may not be captured as symbol occurrences in SCIP.

**Example**:

```java
// Method with generic type parameter
public <T extends ProcessingContext> void process(T context) {  // ❌ ProcessingContext may not be captured
    context.handle();
}

// Field with generic type that should depend on inner type
private final Set<Cache.EntryListener> adapters;  // ✅ Sometimes captured, ❌ sometimes not

// Field using inner type in complex generics
private Map<String, ? extends ProcessingContext> handlers;  // ❌ Likely not captured
```

**Impact**: Type dependencies involving generic type parameters or complex type annotations may be missing from SCIP data even though jQAssistant (bytecode/AST-based analysis) captures them.

**Evidence**: In AxonFramework analysis, `DefaultDispatchInterceptorRegistry` references `ProcessingContext` (confirmed by jQAssistant), but this reference does not appear in SCIP index (520 occurrences checked, none contain ProcessingContext).

**Root Cause**: SCIP indexers (particularly scip-java) may treat type parameters and certain annotation contexts as implicit/contextual and not record them as explicit symbol occurrences.

**Workaround**: There is no reliable workaround in the conversion pipeline. This is an upstream SCIP indexer limitation that would require:

- Enhancement to the SCIP indexer (scip-java) to capture these references
- Post-processing in the conversion script to infer these dependencies (complex and error-prone)

### Static Factory Method Return Types

**Limitation**: When a static factory method is called, SCIP records the class that owns the method but not the return type.

**Example**:

```java
return MessageStream.empty();  // ✅ MessageStream# captured, ❌ MessageStream.Empty# not captured
return MessageStream.single(message);  // ✅ MessageStream# captured, ❌ MessageStream.Single# not captured
```

**Impact**: Type dependencies on inner types that are only reachable through static factory method return types are missing. jQAssistant captures these from bytecode (the compiled return type descriptor is explicit).

### Lambda Inferred Parameter Types

**Limitation**: Lambda parameter types inferred from the functional interface signature are not recorded as symbol occurrences by SCIP.

**Example**:

```java
// Lambda parameter types (p: ProcessingContext, phase: ProcessingLifecycle.Phase) are inferred
processingLifecycle.runOnPreInvocation(pc -> {
    pc.onError((p, phase, e) -> rollback());  // ❌ ProcessingLifecycle.Phase not captured
});
```

**Impact**: Type dependencies that only appear as inferred lambda parameter types are missing. jQAssistant captures these from bytecode where the compiled lambda class contains the explicit parameter types.

### Type Inference (Ternary Expressions and `var`)

**Limitation**: When the Java compiler infers a common supertype for a ternary expression or `var` variable, SCIP does not record that inferred type as an occurrence.

**Example**:

```java
// Java compiler infers Converter as the least-upper-bound type for `converter`
var converter = isEvent ? context.component(EventConverter.class)
                        : context.component(MessageConverter.class);
// ✅ EventConverter# and MessageConverter# captured, ❌ Converter# (inferred LCA) not captured
```

**Impact**: Type dependencies on shared supertypes that appear only through type inference are missing. jQAssistant captures these from bytecode where the compiled local variable has the inferred type.

### Field Types Used Only as Method Arguments

**Limitation**: When a field of type `T` is passed as a method argument, SCIP records the field reference but not the field's declared type.

**Example**:

```java
context.getResource(LegacyResources.AGGREGATE_IDENTIFIER_KEY);
// ✅ context#getResource(). method captured
// ✅ LegacyResources#AGGREGATE_IDENTIFIER_KEY. field captured
// ❌ Context.ResourceKey (the field's declared type) not captured
```

**Impact**: Type dependencies that are transitively implied by field types used as method arguments are missing from SCIP data.

## Troubleshooting

**`jq` not found**

```shell
convertScipIndexToCsvForNeo4jImport: Error: jq is required but not found in PATH.
Install jq: brew install jq (macOS) or apt-get install jq (Linux).
```

→ Install `jq`.

**Binary `.scip` file in `indices/`**

```shell
analyze: Error: INDICES_DIRECTORY 'indices' contains unsupported files (only *.scip.json allowed)
```

→ Convert with `scip print --json index.scip > index.scip.json` then remove the binary.

**`scip print` not found**

```shell
scip: command not found
```

→ Download the scip CLI binary from [github.com/scip-code/scip/releases](https://github.com/scip-code/scip/releases) or run `domains/scip-index-import/examples/installScipCli.sh`.

## Skipping SCIP Import

Pass `--exclude-domain scip-index-import` to skip SCIP import even if `indices/` is non-empty:

```shell
analyze.sh --exclude-domain scip-index-import
```

## GitHub Actions Integration

Use the `indices-upload-name` input of `public-analyze-code-graph.yml` to pass a pre-generated SCIP JSON artifact:

```yaml
jobs:
  generate-scip-index:
    # ... generates index.scip.json and uploads it as 'my-scip-index'
  analyze:
    uses: JohT/code-graph-analysis-pipeline/.github/workflows/public-analyze-code-graph.yml@main
    with:
      analysis-name: my-project-1.0.0
      indices-upload-name: my-scip-index
```

See [`.github/workflows/internal-scip-index-code-example.yml`](.github/workflows/internal-scip-index-code-example.yml) for a full end-to-end CI example.
