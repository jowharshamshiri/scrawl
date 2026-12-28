# Working on scrawl

| Folder | Holds |
|---|---|
| `rack.toml.wstemplate` | The can's name, toolchain, description and needs. Each commit writes `rack.toml` from it, with the commit's version: change this file, not `rack.toml` |
| `rack.toml` | The can's manifest. `rack lock` writes `MODULE.bazel` and `BUILD.bazel` from it |
| `src/`, `specs/`, `proofs/` | The can's source, what its contracts say, and their proofs |
| `conformance/` | Drawings, what their pixels should be by three other programs, pinned by hash, and the program that draws them |
| `limits/` | A crate that proves that it only allocates, and calls every public function of scrawl |
| `tools/` | `bazel.sh`, which builds those programs from this repository, `cases.py`, which writes the files of `conformance/`, and `mutants.sh`, which breaks the can in many places and checks that each defect is found |

You need rack, the project tool of RattleRack, and its toolchain 0.27.376. Before a change is done:

```sh
rack lock && rack test        # every proof, and the tests
conformance/run.sh            # the drawings
(cd limits && ../tools/bazel.sh build //:limits)   # callers can prove their limits
tools/mutants.sh /tmp/scrawl-mutants               # the tests find defects
```

The can holds the first three rows, `README.md` and `LICENSE`: `rack can list` shows what is in it.
