-- Odoo Community has no migration scripts. 20.1 renamed some modules and folded others into their
-- parent: move the database over before "-u all", otherwise their data is created a second time.
-- Only acts on modules which are still installed, so running it again does nothing.
BEGIN;

CREATE TEMP TABLE module_move (old text, new text, rename boolean) ON COMMIT DROP;
INSERT INTO module_move VALUES
    ('hr_skills_event', 'hr_event', true),
    ('hr_skills_slides', 'hr_slides', true),
    ('hr_skills_survey', 'hr_survey', true),
    ('project_hr_skills', 'project_hr', true),
    ('hr_recruitment_skills', 'hr_recruitment', false),
    ('hr_skills', 'hr', false),
    ('account_payment_interco', 'account_payment', false),
    ('sale_project_margin', 'sale_project', false),
    ('sale_expense_margin', 'sale_expense', false),
    ('sale_stock_margin', 'sale_stock', false),
    ('sale_mrp_margin', 'sale_mrp', false),
    ('sale_timesheet_margin', 'sale_timesheet', false),
    ('pos_sale_margin', 'pos_sale', false),
    ('sale_margin', 'sale', false),
    -- no successor: keep their records and tables, just stop loading them
    ('account_edi', NULL, false),
    ('l10n_fr_pdp_pos', NULL, false);

-- The projected margins report of sale_margin went to sale_project, not to sale like the rest.
-- Its action owns a unique URL path and unique view lines, so all of its entries have to follow
UPDATE ir_model_data d SET module = 'sale_project'
 WHERE d.module = 'sale_margin' AND d.name LIKE '%projected\_margins%'
   AND NOT EXISTS (SELECT 1 FROM ir_model_data t WHERE t.module = 'sale_project' AND t.name = d.name)
   AND EXISTS (SELECT 1 FROM ir_module_module WHERE name = 'sale_project' AND state IN ('installed', 'to upgrade'));

DO $$
DECLARE
    m record;
    old_id integer;
    new_id integer;
BEGIN
    FOR m IN SELECT * FROM module_move LOOP
        SELECT id INTO old_id FROM ir_module_module WHERE name = m.old AND state IN ('installed', 'to upgrade');
        CONTINUE WHEN old_id IS NULL;
        RAISE NOTICE 'module % -> %', m.old, coalesce(m.new, '(removed)');

        IF m.rename THEN
            DELETE FROM ir_model_data WHERE module = 'base' AND name = 'module_' || m.new;
            DELETE FROM ir_module_module WHERE name = m.new AND state NOT IN ('installed', 'to upgrade');
            UPDATE ir_module_module SET name = m.new WHERE id = old_id;
            UPDATE ir_model_data SET name = 'module_' || m.new WHERE module = 'base' AND name = 'module_' || m.old;
        END IF;

        IF m.new IS NOT NULL THEN
            -- entries both modules have (models, fields) are dropped, the others change owner
            DELETE FROM ir_model_data d WHERE d.module = m.old
               AND EXISTS (SELECT 1 FROM ir_model_data t WHERE t.module = m.new AND t.name = d.name);
            UPDATE ir_model_data SET module = m.new WHERE module = m.old;
        END IF;

        IF NOT m.rename THEN
            SELECT id INTO new_id FROM ir_module_module WHERE name = m.new;
            IF new_id IS NOT NULL THEN
                UPDATE ir_model_constraint c SET module = new_id WHERE c.module = old_id
                   AND NOT EXISTS (SELECT 1 FROM ir_model_constraint t WHERE t.module = new_id AND t.name = c.name);
                UPDATE ir_model_relation SET module = new_id WHERE module = old_id;
            END IF;
            UPDATE ir_module_module SET state = 'uninstalled' WHERE id = old_id;
        END IF;
    END LOOP;
END
$$;

COMMIT;
