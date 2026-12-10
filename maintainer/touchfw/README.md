# Touch firmware tools (Xiaomi Pad 6, Novatek NT36532)

Tools from the touch firmware analysis (BUGS 287, 2026-12-10). The full write-up is `docs/TOUCH-RESEARCH.md`; short version in `docs/SM8250-FINDINGS.md`, sections
6b and 6c. Firmware files and all analysis outputs: [touchfw-re-20261210.7z](https://drive.usercontent.google.com/download?id=1QGEcwJzNBZ5XCldzyO9veTDEIyPTdphf&export=download&confirm=t) (Google Drive, 1.2 MB, md5 `8f54f9ee`; unpack it and use it as the work folder). No firmware files are in the repository itself: the v18 files are in Xiaomi's pipa kernel source
(`firmware/novatek_nt36532_m82_fw_{csot,tm}.bin.ihex`), v25 is in the port kernel (branch `oppo`, since `walt-hi19x`).

| Tool | What it does |
|---|---|
| `mkihex.py` | `check <bin> <ihex>`: the generator reproduces a known ihex exactly. `x <Image> <offset> <out.ihex>` (any mode word but `check`; offset in decimal): cut a 245760-byte firmware blob from a kernel Image and write it as ihex in the driver's layout |
| `nds32dis.py` | NDS32 (AndeStar V3) disassembler for the code part (ILM). Decodes the 16-bit EX9 (`ex9.it`) and IFC (`ifcall9`, `ifret16`) instructions that binutils leaves undecoded: 100 % coverage |
| `funcs.py` | Function boundaries, call graph, v18 <-> v25 function matching |
| `semdiff.py`, `fdiff.py`, `show.py`, `mmiodiff.py` | Changed functions after register/address normalisation, side-by-side diffs, annotated listings, MMIO accesses per function |
| `scancfg.py` | Dump of the 21 scan-config records (0xa4 bytes each) in the data part (DLM) |
| `fwpatch.py` | Patch a firmware bin at an ILM/DLM address and fix every section CRC (CRC-32/MPEG-2) that the driver checks |
| `patch_E1_nopen_cfg.txt` | The experiment that was NOT done (finger-only scan records at 60/120 Hz; the pen would stop working) |

Run the tools from a work folder (or set `TOUCHFW_WORK=<folder>`) that holds `v18.bin/.ilm/.dlm` and
`v25.bin/.ilm/.dlm`; the analysis files go to `out/` in it. Needs `nds32le-elf-objdump` (Arch: `nds32le-elf-binutils`)
for `nds32dis.py`. Order: split (below), `nds32dis.py` for v18 and v25, `funcs.py v18.ilm v25.ilm out`, then
`semdiff.py`, `mmiodiff.py`, `fdiff.py`, `show.py`, `scancfg.py` as needed.

Layout of a bin: a partition table at offset 0 (per part: bin offset, SRAM address, size; little endian). Code (ILM) at
bin 0x200 -> SRAM 0, data (DLM) at bin 0x22000 -> SRAM 0x100000. Split before disassembling:

```
python3 -c "import struct,sys;b=open(sys.argv[1],'rb').read()
for i,n in ((0,'ilm'),(12,'dlm')):
    o,a,s=struct.unpack_from('<3I',b,i);open(sys.argv[2]+'.'+n,'wb').write(b[o:o+s])" v25.bin v25
python3 nds32dis.py v25.ilm out/v25.full.dis
```

The chip has no flash: the driver loads the firmware into RAM at every boot and resume. A test firmware therefore only
lives as long as the test kernel; boot it with `fastboot boot`, never flash it.
