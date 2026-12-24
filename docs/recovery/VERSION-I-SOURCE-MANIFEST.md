# Version I source provenance
Sporting revision: 78e661b17cff41577eebfe83228ef23e9f9587ab.
Assembly tooling snapshot: f81b7a6ce4dcab0d60ffe298bd650e4c8a10758d (review branch).
Root: docs/private-review/v1-sprint/mountain-correction/
Verified Git blob IDs:
- assemble-production-candidate.mjs: 17ab51c181fd7db6ca68bd82b2f2c2b8e290f578
- fix-production-pass2.mjs: dbba0eb6ca95e025f4645f62c231cfeb52efa670
- assemble-dual-worker-normalized.mjs: d0a4bc0d3e8da6a0eff09a370d06b7ab2f626f13 (sporting revision inventory)
- safe-resume.dual-revision.index.ts: 2206de09e8e21c87b2653580819694fe73aafd2f
- prepare-version-i-mountain.mjs: bdd633c721a6aa675a71fc9b3bf35c47b9e130c9
- patch-delegating-workers.mjs: d52b37a98ff02f199f16633914579df75f455863
- review-route-discovery.sql: c07f772432f02c06f5a0518e9bd7291cecb2ec11
- production-baseline.json: b411b63c1f8352abdcba189ecabc19546cf5e980
- release-route.dual.ts: af97db2357e00e18ef4ced1c43f63b38f20a0a65
Expected normalized core SHA256 from assembly script: 6a429e441ed5237d91369f40aa4cd4b6b1cf04a7ee26e798c62c0875ce2117bc.
Assembly script enforces sporting revision and core fingerprint; Pass2 fix removes duplicate metadata. Neither later script is present in the sporting revision directory inventory. Preserve both provenance anchors; do not claim assembled worker hashes verified. Rebuild and compare locally tested artifacts, then port minimal changes to latest main rather than deploying old worker copies. Review templates and current sources line by line. Full publication and input-loader tests outstanding. No production authorization. Advanced implementation only.
