#!/usr/bin/env bash
# Render build step. Free web services have no pre-deploy command or shell, so the
# database is prepared and seeded here. Both steps are safe to repeat.
set -o errexit -o nounset -o pipefail

bundle install
bin/rails assets:precompile
bin/rails assets:clean
bin/rails db:prepare
bin/rails db:seed
