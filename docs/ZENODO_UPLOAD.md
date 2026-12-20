# Zenodo Deposit & Upload Guide — Hello OS v2/v3 & HK-1

## 1. Deposit Archive Summary

No `ZENODO_TOKEN` credential is provisioned in this environment, so automated API publishing is intentionally omitted. A reproducible deposit package was generated from clean repository `HEAD` (`cefdd26c402eff702f0acda51d3ab3b92f75255c`) via `git archive` and verified with `unzip -tq`.

| Property | Value |
|---|---|
| **Archive Path** | `artifacts/zenodo_deposit_hello_os_v2.zip` *(ignored by Git via `.gitignore`)* |
| **Source Commit (`HEAD`)** | `cefdd26c402eff702f0acda51d3ab3b92f75255c` |
| **Exact Byte Size** | `15463421` bytes (~14.75 MiB) |
| **SHA-256 Checksum** | `18a0d3ede71058d35c7d053a75c67361f51f911704bd5cb72a3b3a894bb75e25` |
| **Integrity Check** | `unzip -tq artifacts/zenodo_deposit_hello_os_v2.zip` (exit code `0`) |

To verify the archive locally before uploading:

```bash
sha256sum artifacts/zenodo_deposit_hello_os_v2.zip
# Expected: 18a0d3ede71058d35c7d053a75c67361f51f911704bd5cb72a3b3a894bb75e25
unzip -tq artifacts/zenodo_deposit_hello_os_v2.zip
```

## 2. Metadata & Licensing Files Included in the Archive

- **`.zenodo.json`**: Zenodo deposit metadata (`upload_type: "publication"`, `publication_type: "preprint"`, version `3.0.0`, creator `Padilla, Axel`, keywords, and `related_identifiers` linking `https://github.com/deliciosoradha/hello-os` and `https://radhikachain.xyz`).
- **`CITATION.cff`**: CFF 1.2.0 citation metadata (`version: "3.0.0"`, `date-released: "2026-12-20"`).
- **`LICENSE`**: **Business Source License 1.1 (BSL 1.1)** (`Licensor: Radhika Chain / Axel Padilla (deliciosoradha)`, Change Date `2030-12-18`, Change License Apache License 2.0), plus attributions for the open predictive academic PDKs (`ASAP7` 7 nm FinFET and `GT2N` 2 nm GAAFET + BSPDN).
- **Compiled Preprints**:
  - `docs/papers/hello_os_v2_asap7_gt2n_silicon_paper.pdf`
  - `docs/papers/radhika_deterministic_fastlane_paper.pdf`
- **Root Checksum Manifest**: `SHA256SUMS.txt` (verified with `sha256sum -c SHA256SUMS.txt` over all tracked files; excludes `.gitignore`d outputs such as `artifacts/zenodo_deposit_hello_os_v2.zip`).

## 3. Step-by-Step Manual Upload Instructions (Zenodo Web UI)

1. Sign in to <https://zenodo.org> (or <https://sandbox.zenodo.org> for a dry run) and open **Upload -> New upload**.
2. Upload the following files:
   - `artifacts/zenodo_deposit_hello_os_v2.zip` (primary archive)
   - Optionally upload `docs/papers/hello_os_v2_asap7_gt2n_silicon_paper.pdf` and `docs/papers/radhika_deterministic_fastlane_paper.pdf` alongside the zip so Zenodo renders inline PDF previews.
3. Reserve a DOI under **Digital Object Identifier** ("Get a DOI now!") if you want to embed the assigned DOI before publishing.
4. Populate the upload form fields to match `.zenodo.json`:
   - **Resource type**: `Publication / Preprint`
   - **Title**: `Hello OS v2/v3 & HK-1: Fail-Closed Hardware Watchdog, URAM/Treeseracto Q4, Timing-Closed 7nm ASAP7 & 2nm GT2N GDSII, and Live T4 CUDA-Q Benchmarks`
   - **Publication date**: `2026-12-20`
   - **Version**: `3.0.0`
   - **Creator**: `Padilla, Axel` (`Radhika Chain Research`)
   - **Access right**: `Open Access`
   - **License**: Select `Other (Open)` (matching `"license": "other-open"` in `.zenodo.json`) and reference the bundled `LICENSE` (BSL 1.1 -> Apache-2.0 on `2030-12-18`).
   - **Related identifiers**:
     - `https://github.com/deliciosoradha/hello-os` (`isSupplementTo`)
     - `https://radhikachain.xyz` (`isDocumentedBy`)
5. Click **Save** and inspect the preview, then click **Publish** to mint the permanent DOI.
6. After publishing, optionally replace the Zenodo placeholder link in `docs/POST_MILESTONE_PUBLIC.md` and `README.md` with the minted DOI URL (`https://doi.org/10.5281/zenodo.<RECORD_ID>`).

## 4. Optional API Upload Workflow (User-Supplied Token)

If you generate a personal access token in Zenodo (**Account -> Applications -> Personal access tokens** with `deposit:write` and `deposit:actions` scopes), export it locally as `ZENODO_TOKEN` in your shell and execute the four-step InvenioRDM/Zenodo REST upload flow:

```bash
# Use https://sandbox.zenodo.org for testing or https://zenodo.org for production
export ZENODO_BASE="https://zenodo.org"
# export ZENODO_TOKEN="<your-personal-access-token>"

# 1. Create a draft deposition and capture its ID and bucket URL
DEP_JSON=$(curl -fsSL -X POST "${ZENODO_BASE}/api/deposit/depositions" \
  -H "Authorization: Bearer ${ZENODO_TOKEN}" \
  -H "Content-Type: application/json" \
  -d '{}')

DEP_ID=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])' <<< "${DEP_JSON}")
BUCKET_URL=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["links"]["bucket"])' <<< "${DEP_JSON}")

# 2. Upload the deposit archive via the bucket endpoint
curl -fsSL --upload-file artifacts/zenodo_deposit_hello_os_v2.zip \
  -H "Authorization: Bearer ${ZENODO_TOKEN}" \
  "${BUCKET_URL}/zenodo_deposit_hello_os_v2.zip"

# 3. Attach metadata built directly from .zenodo.json
python3 -c 'import json; print(json.dumps({"metadata": json.load(open(".zenodo.json"))}))' | \
  curl -fsSL -X PUT "${ZENODO_BASE}/api/deposit/depositions/${DEP_ID}" \
    -H "Authorization: Bearer ${ZENODO_TOKEN}" \
    -H "Content-Type: application/json" \
    -d @-

# 4. Inspect the draft in the Zenodo UI, or publish explicitly when ready:
# curl -fsSL -X POST "${ZENODO_BASE}/api/deposit/depositions/${DEP_ID}/actions/publish" \
#   -H "Authorization: Bearer ${ZENODO_TOKEN}"
```
