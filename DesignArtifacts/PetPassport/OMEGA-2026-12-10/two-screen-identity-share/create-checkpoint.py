import json, hashlib
from pathlib import Path
root=Path(__file__).resolve().parent
plan=json.loads((root/"orchestration-plan.json").read_text())
phases=plan["phases"][:8]
records=[]
def artifact(role,path,candidate=None):
    p=root/path
    a={"role":role,"path":path,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()}
    if candidate is not None: a["candidateId"]=candidate
    return a
concepts=[
 ("C01-PROVENANCE-PLATE-R3","concepts/C01-PROVENANCE-PLATE-R3.json","renders/C01-PROVENANCE-PLATE-R3.png"),
 ("C02-PORTRAIT-COVER","concepts/C02-PORTRAIT-COVER.json","renders/C02-PORTRAIT-COVER.png"),
 ("C03-IDENTITY-LEDGER","concepts/C03-IDENTITY-LEDGER.json","renders/C03-IDENTITY-LEDGER.png"),
 ("C04-PASSPORT-DOSSIER","concepts/C04-PASSPORT-DOSSIER.json","renders/C04-PASSPORT-DOSSIER.png"),
 ("C05-SOURCE-LAYERS","concepts/C05-SOURCE-LAYERS.json","renders/C05-SOURCE-LAYERS.png"),
 ("C06-SHARE-STUDIO","concepts/C06-SHARE-STUDIO.json","renders/C06-SHARE-STUDIO.png"),
]
artifacts_by_phase=[
 [artifact("source-snapshot","inspection/source-snapshot.json"),artifact("behavior-ledger","inspection/behavior-ledger.json")],
 [artifact("context-validation","context-validation.md"),artifact("acceptance-criteria","acceptance-criteria.md")],
 [artifact("concept",p,c) for c,p,_ in concepts],
 [artifact("art-direction","art-direction.md")],
 [artifact("prototype",img,c) for c,_,img in concepts],
 [artifact("comparative-review","comparative-review.md")],
 [artifact("design-spec","design-spec.md"),artifact("selection-record","selection-record.md")],
 [artifact("implementation-contract","implementation-contract.md")],
]
for phase, artifacts in zip(phases,artifacts_by_phase):
    rec={"phase":phase["id"],"planDigest":plan["planDigest"],"modelTier":phase["tier"],"modelConfirmedByUser":True,"artifacts":artifacts}
    if phase.get("agent"):
        rec["agentMode"]="sequential"
        rec["fallbackReason"]="Independent agent dispatch is unavailable in the connected host; this phase used a sequential role-separated model critique and is not independent proof."
    records.append(rec)
checkpoint={
 "request":plan["request"],
 "host":plan["host"],
 "planDigest":plan["planDigest"],
 "evidenceRoot":str(root),
 "records":records,
 "currentModelTier":"highest",
 "modelConfirmedByUser":True
}
(root/"checkpoint-input.json").write_text(json.dumps(checkpoint,ensure_ascii=False,indent=2)+"\n")
print("checkpoint-input.json created with",len(records),"ordered phases and",sum(len(x["artifacts"]) for x in records),"byte-bound artifacts")
