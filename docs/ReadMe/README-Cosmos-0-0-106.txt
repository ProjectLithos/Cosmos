Cosmos OS 0.0.106 - smpframe build repair

Fixes IDE0011 (missing braces) in the version 0.0.105 smpframe command.
The 105 generator produces fully braced C# on clean installations.
The 106 repair target fixes previously generated SmpCommands.cs in-place.
All patch operations are designed to be idempotent.

Install by placing Cosmos-0-0-106.zip in Downloads and invoking UpdateAndRun.bat.
After QEMU boots, test: smpframe
No Git commit. Managed AP execution remains disabled.
