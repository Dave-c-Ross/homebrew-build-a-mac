You don't need the hash before you push, because the update takes two commits. The tag only points at the first commit, and the second commit, which holds the hash, goes on main after the tag.
  The formula has two parts that live in different places:
   Part                                 │ Where it's read from                                       
  ──────────────────────────────────────┼────────────────────────────────────────────────────────────
   The tool's code (bin/, share/)       │ The tarball of the tag v0.3.0, which GitHub builds for you
  ──────────────────────────────────────┼────────────────────────────────────────────────────────────
   The formula (Formula/build-a-mac.rb) │ The main branch, via brew tap
  The hash is the checksum of the tarball. The tarball already contains the formula file, but the copy that sits inside it is never used, so it doesn't matter that its hash line is stale.
  ## Steps

  Run these from your repo clone. In it, bin/build-a-mac already says VERSION="0.3.0".
  # 1. Commit the code changes (the formula can still show the old hash)
  git add -A
  git commit -m "Add latest features ..."
  git push

  # 2. Create the tag on that commit and push it
  git tag v0.3.0
  git push origin v0.3.0

  # 3. Now the tarball exists on GitHub, so compute its hash
  curl -sL https://github.com/Dave-c-Ross/homebrew-build-a-mac/archive/refs/tags/v0.3.0.tar.gz | shasum -a 256
  Then edit Formula/build-a-mac.rb:

  url "https://github.com/Dave-c-Ross/homebrew-build-a-mac/archive/refs/tags/v0.3.0.tar.gz"
  sha256 "<the hash from step 3>"
  # 4. Commit and push ONLY the formula change. Do not touch the tag.
  git add Formula/build-a-mac.rb
  git commit -m "build-a-mac 0.3.0"
  git push
  ## On each Mac

  brew update
  brew upgrade build-a-mac
  build-a-mac apply
  exec zsh
  ## Rules


  • Don't move the tag after step 4. If you delete and recreate v0.3.0, the tarball changes and the hash no longer matches. If you need to fix the code after tagging, make a new version (0.3.1) and repeat the st
  eps.
  • Check the result: brew upgrade failing with a checksum mismatch means the hash or the url doesn't match the tag.
  • Optional: brew install --build-from-source Dave-c-Ross/build-a-mac/build-a-mac after step 4 tests the formula on your own Mac before you rely on it elsewhere.
