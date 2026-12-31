# Import a live resource

Adoption here means: write the configuration for a resource
that already exists, import it, and reach a plan that says
nothing would change. The resource is never modified by being
adopted. Both roots in this repository were adopted this way;
`projects/irc` took in 22 resources with no live change at all.

## The recipe

1. **Read the live resource first.** Use the provider's API or
   dashboard and write the configuration to match what is
   actually there — names, branches, start commands, volumes,
   every attribute the provider manages. Configuration written
   from intention rather than observation produces a plan full
   of corrections; configuration written from observation
   produces an empty one.
2. **Add an `import` block** (or run `tofu import`) with the ID
   format the provider expects. For the Railway provider, the
   formats that mattered here:
   - TCP proxy: `service_id:environment_id:proxy_id`
   - Service variable: `service_id:environment_name:name` — the
     variable's *name*, not an ID.
3. **Run `tofu plan`.** Work through the diff attribute by
   attribute. For each one, decide: is the configuration wrong
   (fix the configuration), or has the live resource drifted
   from what it should be (a real change — stop and treat it as
   one, through a pull request)?
4. **Repeat until the plan is empty**, then apply. An import
   with an empty plan writes only state; nothing live moves.
5. **Remove the `import` blocks** once the state is committed,
   or leave them — they are inert once the resource is in
   state. This repository removes them.

## Traps this stack has already hit

- **Case.** The Railway provider reads service names back
  lowercased, so the configuration says `weechat-mcp-Muse`
  while the dashboard shows "weechat-mcp-Muse". Match the
  provider, not the dashboard.
- **Secrets embedded in live values.** The pi `weechat`
  service's start command contains a relay password. Its
  configuration therefore carries
  `ignore_changes = [start_command, volume]`, and the value is
  never written into this repository. When a live value contains
  a secret, exclude it the same way — do not commit it "just for
  the import."
- **Attributes modelled as blocks.** Volumes on Railway services
  are attributes (`volume = { mount_path, name }`), not nested
  blocks. A plan that insists on recreating a service over a
  modelling difference is a configuration bug, not drift.
