# Optional Adobe handoff

Script 03 version 2.3.23 is a separate candidate for environments where Action1 takes over Adobe servicing. The managed package still uses version 2.3.22. Never copy both files into the same deployment folder.

Before a switch, confirm application coverage, update assignments, timing and reporting for Acrobat, Reader and the other installed Adobe products. Check `-AdobeAuditOnly` on a pilot, verify an actual patch cycle in Action1 and review the results. Keep the existing Adobe channel available for rollback. A switch requires its own review and a regenerated deployment manifest.

Candidate SHA-256

`2F9BD2DE59BEDB36D3FF890C78080F00D6B1889E32DAD08E5936C6D87548AF4B`
