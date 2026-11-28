"""List shelf items with counts in their recorded order."""
import json  # Read the stock file supplied by the operator.
import sys  # Take the file path from the CLI.

def render(items):  # Share the text rendering with existing callers.
    return "\n".join(f"{item['name']}: {item['count']}" for item in items)  # Preserve zero counts and order.

if __name__ == "__main__":  # Keep imports usable by other callers.
    with open(sys.argv[1], encoding="utf-8") as stock_file:  # Accept non-ASCII names.
        print(render(json.load(stock_file)))  # Produce the current CLI text.
