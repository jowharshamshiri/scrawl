# Working on scrawl

| Folder | Holds |
|---|---|
| `rack.toml.wstemplate` | The can's name, toolchain, description and needs. Each commit writes `rack.toml` from it, with the commit's version: change this file, not `rack.toml` |
| `rack.toml` | The can's manifest. `rack lock` writes `MODULE.bazel` and `BUILD.bazel` from it |
| `src/`, `specs/`, `proofs/` | The can's source, what its contracts say, and their proofs |
| `conformance/` | <The standard's files>, pinned by hash, and the program that runs them |
| `limits/` | A crate that proves that it only allocates, and calls every public function of scrawl |
| `tools/` | `bazel.sh`, which builds that program from this repository |

You need rack, the project tool of RattleRack, and its toolchain 0.3.58. Before a change is done:

```sh
rack lock && rack test        # every proof, and the tests
conformance/run.sh            # the standard's cases
(cd limits && ../tools/bazel.sh build //:limits)   # callers can prove their limits
```

The can holds the first three rows, `README.md` and `LICENSE`: `rack can list` shows what is in it.
