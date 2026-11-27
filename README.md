# Make SBX

A simple starting point to set up `sbx` environments with `make` for your future projects without reconfiguring everything each time.

## What Is This Repository For?

This repository gives you a clean, reusable setup so you can start new projects quickly with a consistent way to prepare and run `sbx` environments.

It helps you:
- Keep your configuration organized in one place alongside `.env`.
- Set up one or several environments (for different agents or parallel runs).
- Reuse the same workflow across future projects.

## Setting Up Your Configuration

1. **Duplicate `.env.example`**: copy `.env.example` to `.env` on your machine so you can adapt the settings locally without changing the shared template.
2. **Define your environments**: add one or more environment blocks in `.env` (for example, per agent or for running multiple instances side by side).
3. **Set the tool and working folder**: choose which agent to use and which project folder acts as the workspace.
4. **Configure network and runtime options**: allow only the network endpoints needed (such as a local model server), pass environment settings, and add extra launch options when needed.

## Running Your Agents

Run `make` to list the runnable agents under the ***agent execution*** section, then run the one you need.

## Good Habits for Future Projects

- **Keep `.env.example` clean**: update it when your setup pattern evolves, without putting secrets or personal machine details in it.
- **Reuse this base**: copy it into new projects to get up and running faster.