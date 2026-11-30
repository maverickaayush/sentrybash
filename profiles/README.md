server.conf and lab.conf are bundled severity-weight data parsed by load_profile.
Only high, medium and low keys with positive integer weights are accepted; the
files are never sourced as shell code. Server uses 5/3/1 and lab uses 3/2/1.
Expectations and the available safe fix are currently the same for both profiles.
Web, bastion, Docker and role-specific policy presets remain planned.
