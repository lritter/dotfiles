---
description: Look at the newest screenshot(s) from ~/Screenshots
argument-hint: "[count] [what to do with them]"
---

Screenshots and clipboard images from the laptop sync to `~/Screenshots`
(`latest.png` points at the newest). Run `ls -t ~/Screenshots | grep -vx latest.png | head -5`
to find the newest images, then Read the newest one, or the newest N if the
arguments start with a number. Then do what the rest of the arguments ask:

$ARGUMENTS

If no instruction was given, say briefly what the image shows and ask what to do with it.
