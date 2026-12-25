Set sh = CreateObject("WScript.Shell")
Set env = sh.Environment("Process")
env("CAVE_SSRF_ALLOWLIST") = "127.0.0.1"
env("CAVEMAN_CACHE_WARM") = "off"
sh.Run """" & sh.ExpandEnvironmentStrings("%USERPROFILE%\.caveman\bin\caveman-proxy.exe") & """", 0, False
