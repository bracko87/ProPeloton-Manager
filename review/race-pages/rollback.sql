-- Private disposable review only; never discard an active production checkpoint.
BEGIN;
DROP FUNCTION ppm_workload_review.race_pages_commit(text,bigint,uuid,int,int,int,int,text[],boolean);
DROP FUNCTION ppm_workload_review.race_pages_read(text,bigint,uuid,boolean,int);
DROP FUNCTION ppm_workload_review.race_pages_ingest(text,bigint,uuid,int,text[]);
DROP FUNCTION ppm_workload_review.race_pages_insert_frames(text,int,int,text[]);
DROP FUNCTION ppm_workload_review.race_pages_head(text,bigint,uuid);
DROP FUNCTION ppm_workload_review.race_pages_begin(text,bigint,uuid,uuid,uuid,text,int,int,text);
DROP TABLE ppm_workload_review.race_frame;
DROP TABLE ppm_workload_review.race_page_run;
COMMIT;
