insert into private.companion_photos(role_id,slug,title,tags,preview_asset,storage_path,sort_order) values
('luna','bookshop','Morning at the bookshop','{"wearing": "Lavender cardigan", "where": "Bookshop", "when": "Morning", "mood": "Cheerful", "hair": "Wavy brunette"}'::jsonb,'companion_preview_luna_1','luna/bookshop.jpg',1),
('luna','lakeside','A quiet lakeside afternoon','{"wearing": "Green sweater", "where": "Park", "when": "Afternoon", "mood": "Relaxed", "hair": "Wavy brunette"}'::jsonb,'companion_preview_luna_2','luna/lakeside.jpg',2),
('sophie','garden','An afternoon among flowers','{"wearing": "Pink blouse", "where": "Garden", "when": "Afternoon", "mood": "Cheerful", "hair": "Wavy blonde"}'::jsonb,'companion_preview_sophie_1','sophie/garden.jpg',1),
('sophie','home','A gentle evening at home','{"wearing": "Lavender cardigan", "where": "Home", "when": "Evening", "mood": "Calm", "hair": "Wavy blonde"}'::jsonb,'companion_preview_sophie_2','sophie/home.jpg',2),
('ava','cafe','Evening coffee and conversation','{"wearing": "Navy sweater", "where": "Cafe", "when": "Evening", "mood": "Thoughtful", "hair": "Black bob"}'::jsonb,'companion_preview_ava_1','ava/cafe.jpg',1),
('ava','gallery','A morning full of color','{"wearing": "Blue shirt", "where": "Art gallery", "when": "Morning", "mood": "Cheerful", "hair": "Black bob"}'::jsonb,'companion_preview_ava_2','ava/gallery.jpg',2)
on conflict(role_id,slug) do update set title=excluded.title,tags=excluded.tags,preview_asset=excluded.preview_asset,storage_path=excluded.storage_path,sort_order=excluded.sort_order;
do $$ begin assert (select count(*) from private.companion_photos p join storage.objects o on o.bucket_id='companion-photos' and o.name=p.storage_path where p.active)=6,'all six private originals must exist';end $$;

