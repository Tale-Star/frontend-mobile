# Mobile creation tabs

The three first bottom navigation tabs create content through the same authenticated backend contracts as the web app. Biblioteca remains the saved-content collection and Perfil remains account settings.

- **Imágenes:** guided/free prompt modes, saved characters, scenario and visual style selection, objects, emotion, moment, extra details and optional seed; generated image preview and saving to the library.
- **Cuentos:** persisted story metadata and pages, narrative text, page-specific visual settings and characters; image generation attaches the resulting asset to that page's `visual_config.asset_id` for the existing reader and AR experience.
- **Música:** caption, duration, BPM, voice, language, song/instrumental output, genre/mood/instruments/production and ordered lyric sections; generated audio preview and saving to the library.

Generation requests use the backend's PascalCase field names and poll `Pending`, `Processing`, `Succeeded` and `Failed` jobs. The client does not impose an overall generation time limit. Temporary polling errors retry with backoff; the job ID is retained so tracking can resume. Media uses the signed-in account's authorization.

The existing indexed navigation stack keeps form state and jobs alive while the user changes tabs. Closing the authenticated workspace disposes its controllers and cancels client requests/timers. This does not cancel a generation already accepted by the backend. Drafts and tracking are kept for the current app session, rather than persisted across app restarts.

Generated images and songs are saved with their returned media asset ID. Stories are saved with their story ID. Saving refreshes the library through its existing controller. Child mode retains the protected content views and does not expose the creation forms.

Use the configured `API_BASE_URL` and the backend worker deployment described by the backend repository. No generation model or offline database is bundled into these forms. The app's existing native AR reader and real-backend configuration are retained.
