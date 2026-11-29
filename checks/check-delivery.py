"""Exercise the delivery protocol with an in-memory GitHub response."""
import importlib.util  # Load the same adapter that both clients invoke.
import os  # Isolate the local receipt directory.
from pathlib import Path  # Resolve the adapter independently of the caller.
from tempfile import TemporaryDirectory  # Keep real receipts untouched.
from unittest.mock import patch  # Replace only the external API and CLI arguments.
import sys  # Supply the production entry point with realistic arguments.
from contextlib import redirect_stdout  # Inspect the rendered preview and receipt.
from io import StringIO  # Keep the fixture output local.


root = Path(__file__).resolve().parents[1]  # Locate the repository under test.
spec = importlib.util.spec_from_file_location("delivery", root / ".agents/skills/hm-team-planning-send/scripts/deliver.py")  # Use the installed implementation.
delivery = importlib.util.module_from_spec(spec)  # Isolate the adapter namespace.
spec.loader.exec_module(delivery)  # Load without executing a CLI action.
url = "https://github.com/example/team/issues/12"  # Exercise canonical URL validation.
comments = []  # Record simulated external writes.


def fixture_api(path, *flags, payload=None):  # Implement the minimum issue contract.
    if path.endswith("/comments") and payload:  # Simulate a lost response after a completed POST.
        comments.append(dict(payload, user={"login": "author"}, html_url=url + "#issuecomment-1"))  # Preserve what reached GitHub.
        raise TimeoutError("fixture response lost")  # Leave the receipt uncertain.
    if path.endswith("/comments"):  # Recovery reads every page.
        return [comments]  # Return the paginated gh response shape.
    if path.endswith("/12"):  # Supply canonical issue identity.
        return dict(html_url=url, title="Delivery fixture", id=12)  # Include the title shown in preview.
    return dict(visibility="private", login="author")  # Supply repository and operator metadata.


def invoke(action, document, *args):  # Run the actual CLI flow with mocked transport.
    output = StringIO()  # Capture what the user would see.
    with patch.object(sys, "argv", ["deliver", action, url, str(document), *args]), redirect_stdout(output):  # Keep the exact argument order.
        delivery.main()  # Exercise the normal entry point.
    return output.getvalue()  # Verify the human-facing result.


with TemporaryDirectory() as work, patch.dict(os.environ, XDG_STATE_HOME=''), patch.object(delivery, "api", fixture_api):  # Isolate external effects.
    os.environ["XDG_STATE_HOME"] = work  # Place receipts beside the throwaway fixture.
    document = Path(work) / "approved.md"  # Use a real Unicode document.
    document.write_text("Согласованная редакция", encoding="utf-8")  # Prepare the reviewed version.
    preview = invoke("preview", document)  # Read audience and compute the bound key.
    key = preview.splitlines()[1].split()[-1]  # Emulate approval of this preview.
    assert "private · @author" in preview and not comments  # A preview must leave GitHub untouched.
    document.write_text("Изменённый текст", encoding="utf-8")  # Simulate an edit after review.
    try:  # An old key must fail before the first write.
        invoke("send", document, key)  # Attempt the stale delivery.
    except ValueError:  # The adapter detected drift.
        assert not comments  # Drift cannot create a comment.
    else:  # The changed document must never proceed.
        raise AssertionError("Stale approval accepted")  # Fail the regression check.
    document.write_text("Согласованная редакция", encoding="utf-8")  # Restore the approved material.
    try:  # Simulate a lost acknowledgement.
        invoke("send", document, key)  # The fixture persists the comment then times out.
    except TimeoutError:  # A retry must recover the remote receipt.
        assert invoke("send", document, key).strip() == comments[0]["html_url"]  # Surface the original receipt.
    assert len(comments) == 1  # Never post a duplicate during recovery.
print("Preview, changed revision and recovery passed.")  # Summarize the observable checks.
