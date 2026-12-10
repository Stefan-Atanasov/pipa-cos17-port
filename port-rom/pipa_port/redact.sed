# 8q: personal data out of the collected logs (collect_logs.sh). Extended regex (sed -E). Technical values (versions,
# timestamps, pids, package names) must stay readable. Order matters: MAC addresses before "Connecting to".
# b9 (BUGS 254): toybox sed is slow on alternations (a 150000-line logcat took 74 s). Each slow rule runs only on lines
# that have one of its key words (one literal test per word: "/word/b label"), same output, ~5x faster.
s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<email>/g
s/([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}/<mac>/g
s/\+[0-9][0-9 ]{7,16}[0-9]/<phone>/g
/[Ii][Mm][Ee][Ii]/b i
b ix
:i
s/([Ii][Mm][Ee][Ii][^0-9]{0,6})[0-9]{14,16}/\1<imei>/g
:ix
# passwords and keys (OPPO network share logs Wi-Fi passwords in clear text)
/[Pp]ass/b p
/[Pp]sk/b p
/PSK/b p
/preSharedKey/b p
/wepKey/b p
/pwd/b p
/[Ss]ecret/b p
b px
:p
s/(([Pp]ass[Ww]?(or)?[Dd]|[Pp]sk|PSK|preSharedKey|wepKeys?|pwd|[Ss]ecret)["']?[=:] ?)("([^"\\]|\\.)*"|'[^']*'|[^ ,;}"']+)/\1<redacted>/g
:px
# Wi-Fi names: quoted JSON (also with escaped quotes), key=value, single quotes, URL-encoded id_str, wifi_<name> ids
/[Ss][Ss][Ii][Dd]/b w
/ifi[Nn]ame/b w
/networkName/b w
/configKey/b w
b wx
:w
s/(([Bb]?[Ss][Ss][Ii][Dd]|[Ww]ifi[Nn]ame|networkName|configKey)["']?[=:]? ?)("([^"\\]|\\.)*"|'[^']*'|[^ ,;}^"']+)/\1<ssid>/g
:wx
s/(id_str=)[^] ]*/\1<redacted>/g
s/(id=wifi_)[^},]*/\1<ssid>/g
s/(Connecting to )[^ ]+ (<mac>)/\1<ssid> \2/g
# accounts, people and device names
/ame/b a
/sso/b a
/mobile/b a
/phoneNum/b a
/"dn"/b a
/client/b a
b ax
:a
s/((accountName|account_name|userName|user_name|nickName|nickname|NickName|ssoid|ssoId|mobile|phoneNum|realName|displayName|deviceName|devName|device_name|hostName|"dn"|client)["']?[=:] ?)("([^"\\]|\\.)*"|[^,} ]*)/\1<redacted>/g
:ax
s/(Account \{name=)[^,}]*/\1<redacted>/g
# coordinates
/lat/b l
/lng/b l
/lon/b l
b lx
:l
s/((lat|latitude|lng|lon|longitude)["']?[=:] ?)-?[0-9]+\.[0-9]+/\1<loc>/g
:lx
