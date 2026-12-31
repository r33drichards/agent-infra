# Make your first change through CI

This tutorial makes one small, real change — editing the
description of a variable — and lands it the way every change to
the live stack lands: a pull request shows the plan, the merge
applies it. You will not touch any credentials, and the change
itself alters no infrastructure.

## 1. Get the tools

Clone the repository and enter the development shell, which
provides OpenTofu and the small utilities the workflows use:

```sh
git clone https://github.com/r33drichards/agent-infra
cd agent-infra
nix develop
```

Without Nix, install OpenTofu 1.13 or newer yourself; nothing
else is required for this tutorial.

## 2. Make the change on a branch

```sh
git checkout -b docs/first-change
```

Open `projects/irc/variables.tf` and reword the `description`
of the `bundle_token` variable — for example, append the words
"(See the CI and secrets reference.)" Save the file and check
the formatting matches the project style:

```sh
tofu fmt -check -recursive
```

If that prints a file name, run `tofu fmt` on it and commit the
result as part of your change.

## 3. Commit and open a pull request

```sh
git add -A
git commit -m "Reword the bundle_token description"
git push -u origin docs/first-change
gh pr create --fill
```

## 4. Read the plan

Within a minute, the `tofu` workflow starts on your pull
request. It validates every root and module, then plans
`projects/irc` and writes the plan into the run's summary. Open
the run from the pull request's checks and read the summary.

Because a description change touches no resource, the plan ends
with **"No changes. Your infrastructure matches the
configuration."** That sentence is the point of the exercise: the
plan is where you learn what a change will do *before* anything
is applied, and a wording-only change proves the machinery works
without moving the stack.

## 5. Merge, and watch the apply

Merge the pull request. The merge push starts the same workflow
on `main`, which applies `projects/irc` — again a no-op — and
commits the state back if (and only if) it changed. A final
green run is your confirmation that the whole loop works:
validate, plan, apply, state commit.

## What you have done

You have used the only path by which this stack changes. Real
changes — a new service, a different variable value, a new
module instance — follow exactly these steps; only the plan in
step 4 has more to say. When a task goes beyond a simple edit,
the [how-to guides](../how-to/overview.md) cover running tofu
locally, importing resources that already exist, and operating
the certificate delivery.
