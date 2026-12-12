Cosmos OS 0.0.110: AP native park-context capture (cumulative)

New diagnostic: smpgcboundary
Expected on four CPUs: [SMP GC BOUNDARY] PASS AP native park/resume context=3/3 resumed=3/3

Adds AP-owned stack snapshots at an existing native work-free rendezvous,
per-AP epoch publication, and matching release acknowledgement. All observed
APs are verified dynamically; no hard-coded CPU count or BSP position.

SAFETY: This is not a NativeAOT GC safepoint. No managed AP thread is
attached, no managed root sets are scanned, and no managed execution is
permitted on APs. Existing native parking is a diagnostic foundation only.
