import base64, json, urllib.request, re, sys

# argv[1] 兼容两种形式：裸 token（github_pat_/ghp_）或 https://user:token@... URL
arg = sys.argv[1] if len(sys.argv) > 1 else ""
m = re.search(r"github_pat_[A-Za-z0-9_]+|ghp_[A-Za-z0-9]+", arg)
if m:
    token = m.group(0)
else:
    m2 = re.search(r"https://[^:]+:([^@]+)@", arg)
    if not m2:
        sys.exit("no token found in argv[1]")
    token = m2.group(1)
path = sys.argv[2] if len(sys.argv) > 2 else "index.html"
msg = sys.argv[3] if len(sys.argv) > 3 else "update"
with open(path, "rb") as f:
    content = f.read()
b64 = base64.b64encode(content).decode()

def api(url, data=None, method="GET"):
    req = urllib.request.Request(url, method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("User-Agent", "cryera-deploy")
    body = json.dumps(data).encode() if data else None
    with urllib.request.urlopen(req, body, timeout=60) as r:
        return json.loads(r.read().decode())

try:
    meta = api("https://api.github.com/repos/R1lde0/cryera/contents/" + path + "?ref=main")
except urllib.error.HTTPError as e:
    if e.code != 404:
        raise
    meta = None  # 新文件：创建时无需 sha
if meta is not None:
    remote_b64 = meta["content"].replace("\n", "")
    local_text = content.decode("utf-8")
    remote_text = base64.b64decode(remote_b64).decode("utf-8")
    if remote_text == local_text:
        print("ALREADY SYNCED", path)
        sys.exit(0)
data = {"message": msg, "content": b64}
if meta is not None:
    data["sha"] = meta["sha"]
res = api(
    "https://api.github.com/repos/R1lde0/cryera/contents/" + path,
    data,
    "PUT",
)
print("COMMITTED", path, res["commit"]["sha"][:10])
