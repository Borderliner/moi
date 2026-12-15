-- Run against one isolated -SystemTrace capture. On the A34 the SDL
-- SurfaceView exposes numbered BLAST buffers but no per-buffer FrameTimeline.
CREATE PERFETTO VIEW moi_buffers AS
SELECT ts, name GLOB 'latchBuffer *' AS latched,
       substr(name, instr(name, 'SurfaceView[')) AS buffer
FROM slice
WHERE (name GLOB 'setBuffer *' OR name GLOB 'latchBuffer *')
  AND name GLOB '*SurfaceView[[]org.moi.bench.*(BLAST)#* - [0-9]*';

WITH accepted AS (
  SELECT buffer, min(ts) AS ts FROM moi_buffers WHERE NOT latched GROUP BY buffer
), shown AS (
  SELECT buffer, min(ts) AS ts FROM moi_buffers WHERE latched GROUP BY buffer
)
SELECT count(*) AS accepted, count(shown.ts) AS latched,
       sum(shown.ts IS NULL) AS missing_latch
FROM accepted LEFT JOIN shown USING(buffer);

-- Android delivers a press and a release. The app opens the calendar on
-- release. Match the first present inside the resulting update's section.
WITH events AS (
  SELECT min(ts) FILTER (WHERE name GLOB '*action=DOWN)') AS press,
         min(ts) FILTER (WHERE name GLOB '*action=UP)') AS release
  FROM slice WHERE name GLOB 'publishMotionEvent(*org.moi.bench.daybreak/*'
), response AS (
  SELECT min(p.ts+p.dur) AS finish
  FROM slice p JOIN slice parent ON p.parent_id=parent.id, events
  WHERE p.name='moi present' AND parent.name='touch' AND p.ts>=events.release AND p.dur>=0
)
SELECT round((finish-press)/1e6, 2) AS down_to_present_ms,
       round((finish-release)/1e6, 2) AS up_to_present_ms
FROM events, response WHERE finish IS NOT NULL;

SELECT parent.name, count(*) AS frames, round(avg(p.dur)/1e6, 2) AS mean_present_ms
FROM slice p JOIN slice parent ON p.parent_id=parent.id
WHERE p.name='moi present' AND p.dur>=0
GROUP BY parent.name;
