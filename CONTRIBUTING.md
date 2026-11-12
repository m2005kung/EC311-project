# Working in This Repo

## Folders

| Folder | Contents |
|---|---|
| `src/` | Verilog design files only. One module in each file. The file name is the module name (`uart_tx.v` holds `module uart_tx`). |
| `testbenches/` | One testbench for each module, named `tb_<module>.v`. |
| `constraints/` | `.xdc` files for the board. |
| `host/` | Python scripts that run on the host computer. |
| `vivado/` | Tcl scripts: `build.tcl` makes the project and bitstream, `program.tcl` loads it on the board. |
| `docs/` | Requirements, design notes, block diagrams. |

Do not commit Vivado project folders or generated files. The `.gitignore` file blocks most of them. Commit only source files, so the project can be rebuilt from `src/` and `constraints/`.

## Git Workflow

1. Pull the latest `main`: `git pull`
2. Make a branch for your task: `git switch -c clock-module`
3. Commit small, working steps.
4. Push the branch: `git push -u origin clock-module`
5. Open a pull request on GitHub. Ask one teammate to read it before the merge.

Before you push, make sure your module passes its testbench.

## Verilog Style

- Use `snake_case` for module, signal, and file names.
- Name active-low signals with an `_n` suffix (`rst_n`).
- Use nonblocking assignments (`<=`) in clocked `always` blocks. Use blocking assignments (`=`) in combinational blocks.
- Put a short comment at the top of each file: what the module does, and its inputs and outputs.
- Use `localparam` for constants (baud rate, timing thresholds), not magic numbers.
