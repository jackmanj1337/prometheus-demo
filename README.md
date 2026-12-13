# Prometheus demo

A small tactics battle and its editor, to be built four times with different technology so the results can be compared.

**Status:** no prototype exists yet. This repository holds the plan, the shared specification and the test files.

![Illustration of the reference battle](milestone-0/preview.png)

## Start here

| File | Contents |
| --- | --- |
| [Specification](milestone-0/specification.md) | What every prototype must do. Approved and frozen on 2026-12-12. |
| [Vision](docs/vision.md) | What Prometheus is for |
| [Principles](docs/principles.md) | How it is built |
| [Glossary](docs/glossary.md) | What each term means |
| [Roadmap](docs/roadmap.md) | What comes next, and the review before anything leaves the demo |
| [AGENTS.md](AGENTS.md) | Rules for anyone building a prototype |

The four candidates are Godot with GDScript, C# with Avalonia, TypeScript with React and PixiJS, and Dart with Flutter.

## Commands

You need Python 3.10 or newer. Use `python3` on Linux.

| Command | Purpose |
| --- | --- |
| `python tools/demo.py setup` | Check Python and the shared files |
| `python tools/demo.py compare <folder>` | Compare a prototype's battle logs with the expected ones |
| `python -m unittest discover tests` | Test these tools |

Each prototype will add its own setup and build commands in its folder.

## Demo only

Nothing here is automatically part of the main Prometheus project. Rules, numbers, formats, art and code each need a separate review first.

## Permissions

The art is CC0. See [its sources](milestone-0/art/SOURCES.md). No licence has been chosen for the code and documents yet, so the usual copyright rules apply to them.
