# EC311 FPGA Project

> **Status:** the team has not picked the final project yet. See [docs/project-options.md](docs/project-options.md) for the two candidates.

FPGA final project for EC 311 (Introduction to Digital Logic Design), Fall 2026.

## Team Members

| Name | GitHub |
|---|---|
| Caleb | |
| Dylan | [dsharma21](https://github.com/dsharma21) |
| Lincoln | [lincnchn](https://github.com/lincnchn) |
| Matthew | [m2005kung](https://github.com/m2005kung) |
| Radomir | [radomir-bu](https://github.com/radomir-bu) |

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

### Which Tool Should I Use?

| | Windows | Mac | Linux |
|---|---|---|---|
| Vivado (build, program the board, simulate) | Yes | **No** | Yes |
| Icarus Verilog (simulate only) | Yes | Yes | Yes |
| `make sim` as written | Not by default (no `make`) | Yes | Yes |

- **Windows or Linux:** use Vivado for everything. The Vivado simulator runs the testbenches, so Icarus is optional.
- **Mac:** use Icarus to write and test Verilog. To build the bitstream and program the board, use Vivado on a Windows or Linux machine (a lab computer, a teammate's laptop, or a virtual machine).

### Simulation with Icarus Verilog (optional)

Mac or Linux:

```sh
brew install icarus-verilog    # one time (Mac); on Linux: sudo apt install iverilog
make sim TB=tb_example         # compiles src/*.v + testbenches/tb_example.v, then runs it
```

Windows (install Icarus from https://bleyer.org/icarus/, then run in PowerShell):

```powershell
iverilog -g2012 -o tb_example.vvp -s tb_example (Get-ChildItem src\*.v).FullName testbenches\tb_example.v
vvp tb_example.vvp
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
