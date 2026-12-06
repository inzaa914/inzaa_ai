# INZAA AI

Zero-cost Flutter + Dart Android script-to-video generator for Hindi and English scripts (up to 6,000 words).

## Setup

1. Generate platform scaffolding inside this directory if needed:
   ```bash
   flutter create --org com.inzaa --platforms=android .
   ```
2. Add `NotoSansDevanagari-Regular.ttf` and `NotoSansDevanagari-Bold.ttf` (SIL Open Font License) into `assets/fonts/` for crisp Hindi caption shaping.
3. Optional developer-managed stock proxies (never shown to users):
   ```bash
   flutter build apk --debug \
     --dart-define=INZAA_PEXELS_PROXY_URL=https://your-free-worker.example/pexels \
     --dart-define=INZAA_PIXABAY_PROXY_URL=https://your-free-worker.example/pixabay
   ```
   Without proxies, INZAA AI queries Wikimedia Commons and Internet Archive directly with zero user API keys.
4. Run checks:
   ```bash
   flutter pub get
   flutter test
   ```
