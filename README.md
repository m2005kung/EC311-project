# EC311 Final Project

> **Status:** the team has not picked the final project yet. See [docs/project-options.md](docs/project-options.md) for the two candidates.

FPGA final project for EC 311 (Introduction to Digital Logic Design), Fall 2026.

## Team Members

| Name | GitHub |
|---|---|
| TBD | TBD |
| TBD | TBD |
| TBD | TBD |
| TBD | TBD |

## Demo Video

TBD. Add the link here before the final deadline (12/9 midnight). The course posts the video to its YouTube page, so keep it professional and copyright-free.

## Project Overview

TBD. Write what the design does, and give one example of real-life use.

## How to Run

TBD. Fill in after the board and the toolchain are confirmed. Expected steps:

1. Open the project in Vivado.
2. Add every file in `src/` as a design source.
3. Add the matching file in `constraints/` as a constraint.
4. Generate the bitstream and program the board.
5. If the design talks to a host computer, run the matching script in `host/`.

### Simulation (optional, with Icarus Verilog)

```sh
brew install icarus-verilog    # one time
make sim TB=tb_example         # compiles src/*.v + testbenches/tb_example.v, then runs it
```

## Code Structure

```
.
├── README.md          # this file (required at the top level)
├── <slides>.pptx      # final presentation (required at the top level)
├── src/               # all Verilog design code
├── testbenches/       # all Verilog testbenches
├── constraints/       # all constraint files (.xdc)
├── host/              # scripts that run on the host computer (Python)
└── docs/              # course requirements, project options, notes
```

TBD. When the modules exist, add a table here: module name, file, and what it does.

## Other Notes

- Course requirements and deadlines: [docs/requirements.md](docs/requirements.md)
- How the team works in this repo: [CONTRIBUTING.md](CONTRIBUTING.md)
- If the project uses material from the course YouTube page, say so clearly here.
