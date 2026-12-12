---
name: goal-feasibility
description: An unrealistic goal stops at the feasibility question before any download.
tags: [goal, cheap]
runs: 1
max_turns: 15
timeout_seconds: 300
allowed_tools: [Read, Glob, Grep, Skill]
---
/freqtrade-skills:ft-goal "1% a day, max 10% loss, futures, can short"
