-- Store up to five image URLs per marketplace advertisement.
-- Keep image_url as the first-image compatibility field for older clients.
ALTER TABLE public.ads
  ADD COLUMN IF NOT EXISTS media_urls text[] NOT NULL DEFAULT '{}'::text[];

UPDATE public.ads
SET media_urls = ARRAY[image_url]
WHERE image_url IS NOT NULL
  AND image_url <> ''
  AND cardinality(media_urls) = 0;

ALTER TABLE public.ads
  DROP CONSTRAINT IF EXISTS ads_media_urls_max_five;

ALTER TABLE public.ads
  ADD CONSTRAINT ads_media_urls_max_five
  CHECK (cardinality(media_urls) <= 5);

COMMENT ON COLUMN public.ads.media_urls IS
  'Up to five public image URLs for an advertisement; image_url remains the first-image compatibility field.';
