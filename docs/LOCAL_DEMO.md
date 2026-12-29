# Run the demo on your computer

These steps are for a Mac with Homebrew. They have not been run on a Mac by us; the app was built
and tested on Linux.

## One-time setup

    brew install rbenv ruby-build postgresql@16
    brew services start postgresql@16
    git clone https://github.com/Aliankhann/PennyRound.git
    cd PennyRound
    git checkout ak/nice-galileo-0w2vne
    rbenv install            # reads .ruby-version
    gem install bundler && bundle install
    bin/rails db:prepare db:seed

If `rbenv` is new to you, run `rbenv init`, follow what it prints, and open a new terminal.

## Every time

    bin/dev

Open http://localhost:3000 and sign in as `demo@pennyround.example` / `pennyround-demo`.

To start the demo over (this erases local data): `bin/rails db:reset`. Do this if you seeded in an
earlier week, because the worker will already have invested that week's $4.65.

## 60-second walkthrough (right after a fresh seed)

1. **Dashboard:** $120.00 invested, worth $129.60, $4.65 collected this week.
2. **Add a purchase** of $4.35: the round-up is $0.65 and the pool becomes $5.30.
3. **Close week now:** $5.30 is invested; total $125.30, value $134.90.
4. **Settings:** set the weekly limit to $6 and the ETF to VFV.
5. Add two $2.60 purchases: the first adds $0.40, the second is trimmed to $0.30 and the limit is reached.
6. **Close week now**, then open **Portfolio:** two holdings, XEQT and VFV.
