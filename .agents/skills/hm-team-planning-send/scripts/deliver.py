"""Preview or deliver a reviewed document to an existing GitHub issue."""
import argparse  # Distinguish preview from a deliberate delivery.
import fcntl  # Serialize submissions on the supported Unix hosts.
import hashlib  # Bind authorization to the audience, author, target and content.
import json  # Pass document text as data to gh.
import os  # Restrict receipt permissions and honor the local state directory.
from pathlib import Path  # Read UTF-8 documents and persist delivery receipts.
import re  # Accept only canonical github.com issue URLs.
import subprocess  # Use the operator's authenticated GitHub CLI.
import sys  # Print a concise failure for the calling skill.


def api(path, *options, payload=None):  # Pin the host even outside a checkout.
    command = ["gh", "api", "--hostname", "github.com", *options, path]  # Use argv without a shell.
    if payload is not None:  # POST only when a body was explicitly supplied.
        command.extend(["--method", "POST", "--input", "-"])  # Preserve Markdown and Unicode.
    result = subprocess.run(command, input=json.dumps(payload) if payload else None, text=True, stdout=subprocess.PIPE, check=True)  # Errors remain on stderr.
    return json.loads(result.stdout)  # Fail closed on malformed replies.


def inspect_target(url):  # Resolve the actual audience and issue before each action.
    match = re.fullmatch(r"https://github\.com/([\w.-]+/[\w.-]+)/issues/([1-9]\d*)", url, re.ASCII)  # Reject fragments, redirects and pull URLs.
    if not match:  # Never guess a recipient.
        raise ValueError("Укажите полный URL существующей GitHub Issue.")  # Explain the supported destination.
    repo, number = match.groups()  # Build relative API endpoints from validated components.
    path = f"repos/{repo}/issues/{number}"  # Both inspection and delivery use the same target.
    issue = api(path)  # GitHub's issues API also returns pull requests.
    if issue["html_url"] != url or "pull_request" in issue:  # Catch renames, transfers and PR numbers.
        raise ValueError("Требуется актуальный адрес обычной Issue.")  # Require an explicit new destination.
    return path, [url, issue["id"], issue["title"], api(f"repos/{repo}")["visibility"], api("user")["login"]]  # Include stable issue identity.


def deliver(path, audience, body):  # Preserve uncertain deliveries across retries.
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "hm-team-planning/deliveries"  # Receipts contain no document text.
    state.mkdir(parents=True, exist_ok=True, mode=0o700)  # Keep state local.
    key = hashlib.sha256(json.dumps([audience[1], body]).encode()).hexdigest()  # Keep the same delivery identity across issue title or visibility changes.
    marker = f"<!-- hm-team-planning-delivery:{key} -->"  # Locate the exact comment after a lost response.
    with (state / key).open("a+", encoding="utf-8") as receipt:  # Never replace a locked inode.
        fcntl.flock(receipt, fcntl.LOCK_EX)  # Serialize reads and writes for this delivery.
        receipt.seek(0)  # Inspect previous attempts under the lock.
        previous = receipt.read().splitlines()  # First line records intent before the network call.
        if previous:  # A previous POST may already have succeeded.
            pages = api(path + "/comments", "--paginate", "--slurp")  # Search all pages without posting again.
            for page in pages:  # gh returns one array per page.
                for comment in page:  # Only accept a receipt from the reviewed account.
                    if comment["user"]["login"] == audience[-1] and comment["body"] == body + "\n\n" + marker:  # Match the hidden marker.
                        return comment["html_url"]  # Recover the original receipt.
            raise ValueError("Доставка не подтверждена. Проверьте историю задачи перед новой попыткой.")  # Never repeat an ambiguous POST.
        receipt.write("pending\n")  # Reserve the delivery before writing externally.
        receipt.flush()  # Send the intent to the filesystem.
        os.fsync(receipt.fileno())  # Preserve the intent across a process crash.
        reply = api(path + "/comments", payload={"body": body + "\n\n" + marker})  # Exactly one external write.
        receipt.write(reply["html_url"] + "\n")  # Retain the provider's receipt locally.
        return reply["html_url"]  # Surface the confirmed destination.


def main():  # Keep preview and send on the same verification path.
    parser = argparse.ArgumentParser(description=__doc__)  # Describe accepted arguments to operators.
    parser.add_argument("action", choices=["preview", "send"])  # Default to neither action.
    parser.add_argument("url")  # Require an explicit target.
    parser.add_argument("file", type=Path)  # Bind authorization to actual file contents.
    parser.add_argument("key", nargs="?")  # Sending needs the preview digest.
    args = parser.parse_args()  # Validate CLI shape before accessing GitHub.
    body = args.file.read_text(encoding="utf-8")  # Use the same exact text for preview and send.
    if not body.strip():  # Reject empty drafts.
        raise ValueError("Документ пуст.")  # Avoid posting an empty marker.
    path, audience = inspect_target(args.url)  # Refresh visibility and identity even after preview.
    key = hashlib.sha256(json.dumps([audience, body], ensure_ascii=False).encode()).hexdigest()  # Bind review to current state.
    if args.action == "preview":  # A preview performs only GET requests.
        print(f"{audience[0]} · {audience[2]} · {audience[3]} · @{audience[4]}\nКлюч {key}\n\n{body}")  # Show what is being approved.
        return  # Never fall through to delivery.
    if key != args.key:  # Detect changed content, identity or audience.
        raise ValueError("Редакция или адресат изменились. Обновите предпросмотр.")  # Require a matching preview.
    print(deliver(path, audience, body))  # Return only a verified receipt.


if __name__ == "__main__":  # Support direct use by either skill client.
    try:  # Convert routine adapter failures to actionable CLI errors.
        main()  # Run the requested operation.
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:  # Include auth, filesystem and network errors.
        sys.exit(str(error))  # Return failure to the invoking client.
