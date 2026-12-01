extends TTTest
## No banned term in committed text. The list is private/banned_terms.txt (git-ignored);
## without it the repo scan passes with a note.

func test_the_scanner_finds_whole_words_in_any_case() -> void:
	var hits := TTBannedTerms.scan_text("one line\nA Made-Up Name here\nmadeupnamesake", ["made-up name", "nothing"])
	eq(hits, ["line 2: made-up name"], "whole words, any case")
	eq(TTBannedTerms.scan_text("x (a+b) y", ["(a+b)"]), ["line 1: (a+b)"], "special characters are literal")

func test_committed_text_has_no_banned_terms() -> void:
	var list := TTBannedTerms.terms()
	if list.is_empty():
		print("  note: %s is absent or empty; the banned-term scan did not run" % TTBannedTerms.LIST)
		ok(true, "nothing to check")
		return
	var files := TTBannedTerms.files()
	ok(files.size() > 20, "found the committed files (%d)" % files.size())
	var hits := TTBannedTerms.scan_repo(list)
	for h in hits:
		failures.append("%s: banned term in %s" % [current, h])
	checks += 1
