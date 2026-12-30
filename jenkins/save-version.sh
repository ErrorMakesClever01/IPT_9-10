#!/usr/bin/env bash
# Writes the version that was just deployed into k8s/company/*-<service>.yaml and pushes it to Git.
# Called by the Jenkinsfile, which sets SERVICE, TAG, BRANCH and the Git login.
set -euo pipefail

for try in 1 2 3; do                                  # another job or person may push at the same moment: try again
  git fetch origin "$BRANCH"
  git checkout -f -B save-version FETCH_HEAD          # always start from the newest commit of the branch
  file=$(ls k8s/company/*-"$SERVICE".yaml)
  sed -i -E "s#(image: [^ ]+/strata/$SERVICE:)[^ ]+#\1$TAG#" "$file"
  grep -q "/strata/$SERVICE:$TAG" "$file" || { echo "No image line for $SERVICE in $file"; exit 1; }
  if git diff --quiet -- "$file"; then echo "Git already has $TAG"; exit 0; fi
  git -c user.name="Jenkins" -c user.email="jenkins@localhost" commit -m "Deploy $SERVICE $TAG" -- "$file"
  if git push origin "HEAD:$BRANCH"; then echo "Saved $SERVICE $TAG in Git"; exit 0; fi
done
echo "Could not push to $BRANCH after 3 tries"; exit 1
