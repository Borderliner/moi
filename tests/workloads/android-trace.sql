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

-- Each trace contains one process and one sweep of each Sona phase.
-- Count distinct SurfaceView buffers latched during the present interval.
-- Queued frames can cross a phase boundary, so use the first and last
-- observed latch for the rate instead of dividing by the phase duration.
WITH phases AS (
  SELECT parent.name AS phase, min(p.ts+p.dur) AS start_ts, max(p.ts+p.dur) AS end_ts
  FROM slice p JOIN slice parent ON p.parent_id=parent.id
  WHERE p.name='moi present' AND p.dur>=0
    AND parent.name IN ('library','dismiss','titles-scroll','queue-scroll','swipe')
  GROUP BY parent.name
), samples AS (
  SELECT buffer, min(ts) AS stamp FROM moi_buffers
  WHERE latched AND buffer GLOB '*org.moi.bench.sona/*' GROUP BY buffer
)
SELECT phase, count(*) AS latched,
       round(1e9*(count(*)-1)/nullif(max(stamp)-min(stamp),0),1) AS latch_fps
FROM phases JOIN samples ON stamp BETWEEN start_ts AND end_ts
GROUP BY phase HAVING count(*)>1;
