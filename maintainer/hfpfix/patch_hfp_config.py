#!/usr/bin/env python3
"""pipa port BUGS 285: audio route for Bluetooth HFP client calls (tablet answers a phone's call).

libhfp (start_hfp) opens 4 PCMs: <usecase out id> playback + <usecase in id> capture, then hfp_pcm_dev_id both ways.
Xiaomi's config pointed them at 5 (AFE proxy, playback only), 12 and 39 (TX CDC DMA5, capture only): start_hfp
failed with "cannot set hw params", and the hfp-sco paths were empty (as in Qualcomm's kona reference). New route:
  downlink BT -> speaker: AFE port loopback "TERT_TDM_RX_0 Port Mixer SLIM_7_TX" (kernel hi19w adds the control;
                          Qualcomm's kona design does the same into WSA_CDC_DMA_RX_0)
  uplink mic -> BT:       ASM loopback MultiMedia6 (pcm 34): TX_CDC_DMA_TX_3 -> SLIMBUS_7_RX
  ports:                  usecase out 12 = MultiMedia10 playback starts TERT_TDM_RX_0 (no data, AFE loopback mixes in),
                          usecase in 36 = SLIMBUS_7 hostless capture starts SLIMBUS_7_TX, hfp_pcm_dev_id 34 = MM6.
usage: patch_hfp_config.py mixer|platform <in> <out>
"""
import re, sys

PATHS = '''
    <!-- pipa port BUGS 285: HFP client call route (see maintainer/hfpfix/patch_hfp_config.py) -->
    <path name="hfp-sco speaker">
        <ctl name="TERT_TDM_RX_0 Audio Mixer MultiMedia10" value="1" />
        <ctl name="HFP_SLIM7_UL_HL Switch" value="1" />
        <ctl name="TERT_TDM_RX_0 Port Mixer SLIM_7_TX" value="1" />
        <ctl name="MultiMedia6 Mixer TX_CDC_DMA_TX_3" value="1" />
        <ctl name="SLIMBUS_7_RX Audio Mixer MultiMedia6" value="1" />
    </path>
    <path name="hfp-sco-wb speaker">
        <ctl name="BT SampleRate" value="KHZ_16" />
        <path name="hfp-sco speaker" />
    </path>
'''
ANCHOR = re.compile(r'(\n[ \t]*<path name="hfp-sco-wb headphones">\s*<path name="hfp-sco headphones" />\s*</path>\n)')


def mixer(s):
    assert 'pipa port BUGS 285' not in s, "already patched"
    assert len(ANCHOR.findall(s)) == 1, "hfp-sco-wb headphones block not found once"
    return ANCHOR.sub(lambda m: m.group(1) + PATHS, s)


def platform(s):
    assert 'pipa port BUGS 285' not in s, "already patched"
    for uc in ('USECASE_AUDIO_HFP_SCO', 'USECASE_AUDIO_HFP_SCO_WB'):
        pat = re.compile(r'([ \t]*)<usecase name="%s" type="in" id="12" />' % uc)
        assert len(pat.findall(s)) == 1, uc
        s = pat.sub(lambda m: '%s<!-- pipa port BUGS 285 -->\n%s<usecase name="%s" type="out" id="12" />\n'
                    '%s<usecase name="%s" type="in" id="36" />' % (m.group(1), m.group(1), uc, m.group(1), uc), s)
    pat = re.compile(r'<param key="hfp_pcm_dev_id" value="39"/>')
    assert len(pat.findall(s)) == 1, "hfp_pcm_dev_id"
    return pat.sub('<param key="hfp_pcm_dev_id" value="34"/>', s)


if __name__ == '__main__':
    mode, src, dst = sys.argv[1:4]
    s = open(src, encoding='utf-8').read()
    out = {'mixer': mixer, 'platform': platform}[mode](s)
    open(dst, 'w', encoding='utf-8').write(out)
    print(f"{mode}: {src} -> {dst}")
