-- ============================================================================
-- Standard IV Tanzania English Demo Lessons (DEMO CONTENT — NOT PUBLISHED)
-- ============================================================================
-- Six original demonstration lessons for Tanzania Primary Education,
-- Standard IV English Language (TIE 2023 Basic Education Curriculum),
-- plus two linked "Shorts" micro-lessons per lesson.
--
-- Safety properties:
--   * Every lesson/Short is status='draft', is_published=false.
--   * Every question is review_status='draft', is_published=false.
--   * Lesson summaries are prefixed "DEMO —" and body_markdown starts with
--     a DEMO banner, so the content is identifiable in every UI.
--   * All ids live in reserved demo ranges (d0000000 lessons,
--     d1000000 shorts, d2000000 questions, d3000000 quizzes) so the whole
--     set can be located and removed independently:
--       delete from public.question_bank where id::text like 'd2%';
--       delete from public.quizzes      where id::text like 'd3%';
--       delete from public.lessons      where id::text like 'd_______%';
--   * No learner accounts, learner progress, or achievements are created.
--   * All instructional text is original LearnTZ content written for this
--     demonstration. No TIE textbook text, exercises, stories, or
--     illustrations are reproduced. Competence codes/titles and subtopic
--     titles are official curriculum taxonomy references already seeded
--     in this database; no competency identifiers are invented.
--
-- Competency mapping (Standard IV English, TIE_PRIMARY_2023):
--   1. Vocabulary Around Us            -> 1.1 (+ subtopic a/c)
--   2. Talking About Quantities        -> 1.2 (subtopic a: some/many/any/much)
--   3. Prepositions of Place and Time  -> 1.2 (subtopic b)
--   4. Talking About Past Events       -> 1.2 (subtopic c: simple past,
--                                              past continuous)
--   5. Words That Sound Alike          -> 3.1 (subtopic a/b)
--   6. Creative Writing: My School Day -> 3.3 (subtopic b), with secondary
--                                              3.2 message-writing practice
-- ============================================================================

begin;

-- Shared hierarchy resolution (TZ / TIE / PRIMARY / STANDARD_4 /
-- tie-pri-english-standard4 / TIE_PRIMARY_2023)
create temp table _std4_en_demo_ctx on commit drop as
select
  (select id from public.curricula
   where country_code = 'TZ' and code = 'TIE' limit 1) as curriculum_id,
  (select id from public.curriculum_versions
   where version_code = 'TIE_PRIMARY_2023' limit 1) as curriculum_version_id,
  (select id from public.education_levels
   where code = 'PRIMARY' limit 1) as education_level_id,
  (select id from public.education_grades
   where code = 'STANDARD_4' limit 1) as grade_id,
  (select id from public.subjects
   where code = 'tie-pri-english-standard4' limit 1) as subject_id;

-- LESSON 1 — Vocabulary Around Us (1.1)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000001',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),
  'Vocabulary Around Us',
  'DEMO — Standard IV English. Learners name everyday objects at home, at school, at the market and at the hospital, say where each object belongs, and use the words in short sentences.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Vocabulary Around Us

## Introduction
Look around you. Every place you go — your home in Morogoro, your classroom, the market at Kariakoo in Dar es Salaam, or the hospital in Mwanza — is full of objects with English names. When you know the English word for an object, you can talk about it, ask for it, and describe it. In this lesson you will learn the names of everyday objects in four places and practise using the words in sentences.

## Learning objectives
By the end of this lesson, you will be able to:
- Name at least four objects found at home, at school, at the market, and at the hospital
- Say which place each object belongs to
- Use new words in short, correct sentences
- Describe an object with one describing word (for example: a big sufuria, a clean desk)

## Prerequisite knowledge
You already know letters and simple words such as book, chair and water from Standard III. You can read short sentences and say your name, your home place, and your school name in English.

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
A **place** is where something is found. Objects belong to places. A sufuria (cooking pot) belongs in the kitchen at home. A chalkboard belongs in the classroom. Mangoes belong at the market. A thermometer belongs at the hospital.

When we **relate** a word to an object, we match the word with the thing it names. Say the word, point to the object, and remember both together. For example, point to a chair and say: "This is a chair. A chair is at school."

We also describe objects. Describing words tell us what an object is like: big, small, clean, broken, hot, cold, new, or old. A good sentence names the object and describes it: "The new bicycle is outside." "Mama bought fresh tomatoes at the market."

## Worked example
Teacher: Look at the classroom picture. Point to the objects and say their names.
Learner: "This is a desk. This is a chair. This is a chalkboard. This is a book."
Teacher: Which place do these objects belong to?
Learner: "They belong at school, in the classroom."
Teacher: Now describe one object.
Learner: "My desk is clean and strong."

## Guided practice
Work with a partner. Your teacher shows a picture card. Say the word, then say the place.
- Card 1: a sufuria — "This is a sufuria. It is at home, in the kitchen."
- Card 2: a syringe — "This is a syringe. It is at the hospital."
- Card 3: a basket of mangoes — "These are mangoes. They are at the market."
- Card 4: a ruler — "This is a ruler. It is at school."

## Independent practice
1. Draw or list two objects you can see at home. Write one sentence about each.
2. Write the place for each object: bed, chalkboard, oranges, thermometer.
3. Choose one object in your classroom and describe it in one sentence.

## Lesson summary
- Words name the objects around us.
- Objects belong to places: home, school, market, hospital.
- Describing words tell us what an object is like.
- A complete sentence can name an object, its place, and its description.

## Real-life application
Next time you go shopping with your mother at the market in Arusha, name the objects you see in English: "This is a tomato. This is a basket. This is money." The more you name objects, the more English words you will remember.

## Suggested visual resources
- Picture cards or photographs of a home kitchen, a classroom, a market stall, and a hospital room.
- Real objects from the classroom: a book, a ruler, a chair, a water bottle.
- A simple four-column place chart (Home | School | Market | Hospital) on the board.

## Optional extension activity
Make your own picture dictionary. Draw four objects from your home, label each drawing with its English word, and write one sentence. Bring it to class and read it to a friend.
$body$,
  40,
  'en',
  'standard',
  'core_instruction',
  false,
  1,
  $$["Name at least four objects found at home, at school, at the market, and at the hospital", "Say which place each object belongs to", "Use new words in short, correct sentences", "Describe an object with one describing word (for example: a big sufuria, a clean desk)"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Name at least four objects from different places around home and school", "cognitive_level": "knowledge", "assessable": true, "assessment_evidence": "Formative matching and naming questions"}, {"id": "lo-2", "outcome": "State the place where an object belongs", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Place-matching and fill-in questions"}, {"id": "lo-3", "outcome": "Use vocabulary in short sentences and describe objects", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer sentence writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nLook around you. Every place you go — your home, your classroom, the market, or the hospital — is full of objects with English names. When you know the English word for an object, you can talk about it, ask for it, and describe it. In this lesson you will learn the names of everyday objects in four places and practise using the words in sentences."}, {"type": "callout", "style": "tip", "title": "How to remember a new word", "content": "Say the word, point to the object, and remember both together. Point to a chair and say: This is a chair. A chair is at school."}, {"type": "definition", "term": "relate", "pronunciation": "/ri-LEIT/", "definition": "To match or connect a word with the thing it names, or to show how things belong together.", "example": "Relate the word sufuria with the cooking pot in the kitchen."}, {"type": "example", "title": "Worked example: naming classroom objects", "problem": "Look at the classroom picture. Name the objects, say their place, then describe one object.", "steps": ["Say the word and point: This is a desk. This is a chair. This is a chalkboard.", "Say the place: They belong at school, in the classroom.", "Describe one object: My desk is clean and strong."], "takeaway": "A strong answer names the object, gives its place, and adds a describing word."}, {"type": "markdown", "body": "## Places and their objects\n\n**At home:** bed, sufuria, cup, spoon, blanket, broom.\n\n**At school:** desk, chair, chalkboard, ruler, exercise book, pencil.\n\n**At the market:** mango, tomato, basket, banana, cloth, money.\n\n**At the hospital:** bed, thermometer, syringe, medicine, bandage, doctor."}, {"type": "diagram", "image_url": "lesson-media/tz/std4/en-place-chart.png", "caption": "Suggested visual: a four-column chart — Home, School, Market, Hospital — with a small drawing of one object under each heading.", "alt_text": "A chart with four columns labelled Home, School, Market and Hospital, each with a picture of a typical object."}, {"type": "checkpoint", "question": "A thermometer is used at the hospital. Which place does a thermometer belong to?", "options": ["At home", "At school", "At the hospital", "At the market"], "correct_index": 2, "explanation": "A thermometer measures body temperature, so it belongs at the hospital."}, {"type": "markdown", "body": "## Describing objects\n\nDescribing words tell us what an object is like: big, small, clean, broken, hot, cold, new, old.\n\n- The new bicycle is outside.\n- Mama bought fresh tomatoes at the market.\n- Please sit on a clean chair."}, {"type": "checkpoint", "question": "Which sentence describes an object correctly?", "options": ["The mango is sister.", "Sit on the chair quickly big.", "The big sufuria is in the kitchen.", "An is market the at hospital."], "correct_index": 2, "explanation": "The big sufuria is in the kitchen names the object, describes it, and gives its place."}, {"type": "summary", "title": "Lesson summary", "content": "Words name the objects around us. Objects belong to places: home, school, market and hospital. Describing words tell us what an object is like. A complete sentence can name an object, its place, and its description."}]$$::jsonb,
  $$[{"id": "act-1", "title": "Picture-card naming in pairs", "activity_type": "pair", "estimated_minutes": 8, "learning_objective": "Name objects and their places aloud", "required_materials": "Picture cards of home, school, market and hospital objects", "instructions": "Partner A shows a card. Partner B says: This is a ___. It is at the ___. Swap roles and continue.", "expected_response": "Learners name each object and its correct place", "assessment_criteria": "Object names and places are spoken correctly"}, {"id": "act-2", "title": "Place chart sorting", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Sort objects into the places they belong to", "required_materials": "Exercise book or place chart (Home | School | Market | Hospital)", "instructions": "Write each object word under the correct place heading. There are four objects for each place.", "expected_response": "Words sorted into four place columns", "assessment_criteria": "At least three of four objects are in the correct place"}, {"id": "act-3", "title": "Describe an object for a friend", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Describe an object with a describing word", "required_materials": "One classroom object per pair", "instructions": "Partner A describes the object without naming it. Partner B guesses the object, then both write a sentence about it.", "expected_response": "Spoken description and one written sentence", "assessment_criteria": "Sentence names the object and uses a describing word correctly"}, {"id": "act-4", "title": "Home object hunt (extension)", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Apply vocabulary to objects at home", "required_materials": "Paper and pencil at home", "instructions": "Draw or list four objects at home. Label each with its English word and write one sentence about it.", "expected_response": "Labelled drawings or list with sentences", "assessment_criteria": "Words are spelled correctly and sentences are complete"}]$$::jsonb,
  'Formative matching/naming (lo-1, lo-2); end-of-lesson short answers assessed for correct object names, places, and describing words (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000001', 1, 'Vocabulary Around Us', 'DEMO — Standard IV English. Learners name everyday objects at home, at school, at the market and at the hospital, say where each object belongs, and use the words in short sentences.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Vocabulary Around Us

## Introduction
Look around you. Every place you go — your home in Morogoro, your classroom, the market at Kariakoo in Dar es Salaam, or the hospital in Mwanza — is full of objects with English names. When you know the English word for an object, you can talk about it, ask for it, and describe it. In this lesson you will learn the names of everyday objects in four places and practise using the words in sentences.

## Learning objectives
By the end of this lesson, you will be able to:
- Name at least four objects found at home, at school, at the market, and at the hospital
- Say which place each object belongs to
- Use new words in short, correct sentences
- Describe an object with one describing word (for example: a big sufuria, a clean desk)

## Prerequisite knowledge
You already know letters and simple words such as book, chair and water from Standard III. You can read short sentences and say your name, your home place, and your school name in English.

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
A **place** is where something is found. Objects belong to places. A sufuria (cooking pot) belongs in the kitchen at home. A chalkboard belongs in the classroom. Mangoes belong at the market. A thermometer belongs at the hospital.

When we **relate** a word to an object, we match the word with the thing it names. Say the word, point to the object, and remember both together. For example, point to a chair and say: "This is a chair. A chair is at school."

We also describe objects. Describing words tell us what an object is like: big, small, clean, broken, hot, cold, new, or old. A good sentence names the object and describes it: "The new bicycle is outside." "Mama bought fresh tomatoes at the market."

## Worked example
Teacher: Look at the classroom picture. Point to the objects and say their names.
Learner: "This is a desk. This is a chair. This is a chalkboard. This is a book."
Teacher: Which place do these objects belong to?
Learner: "They belong at school, in the classroom."
Teacher: Now describe one object.
Learner: "My desk is clean and strong."

## Guided practice
Work with a partner. Your teacher shows a picture card. Say the word, then say the place.
- Card 1: a sufuria — "This is a sufuria. It is at home, in the kitchen."
- Card 2: a syringe — "This is a syringe. It is at the hospital."
- Card 3: a basket of mangoes — "These are mangoes. They are at the market."
- Card 4: a ruler — "This is a ruler. It is at school."

## Independent practice
1. Draw or list two objects you can see at home. Write one sentence about each.
2. Write the place for each object: bed, chalkboard, oranges, thermometer.
3. Choose one object in your classroom and describe it in one sentence.

## Lesson summary
- Words name the objects around us.
- Objects belong to places: home, school, market, hospital.
- Describing words tell us what an object is like.
- A complete sentence can name an object, its place, and its description.

## Real-life application
Next time you go shopping with your mother at the market in Arusha, name the objects you see in English: "This is a tomato. This is a basket. This is money." The more you name objects, the more English words you will remember.

## Suggested visual resources
- Picture cards or photographs of a home kitchen, a classroom, a market stall, and a hospital room.
- Real objects from the classroom: a book, a ruler, a chair, a water bottle.
- A simple four-column place chart (Home | School | Market | Hospital) on the board.

## Optional extension activity
Make your own picture dictionary. Draw four objects from your home, label each drawing with its English word, and write one sentence. Bring it to class and read it to a friend.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nLook around you. Every place you go — your home, your classroom, the market, or the hospital — is full of objects with English names. When you know the English word for an object, you can talk about it, ask for it, and describe it. In this lesson you will learn the names of everyday objects in four places and practise using the words in sentences."}, {"type": "callout", "style": "tip", "title": "How to remember a new word", "content": "Say the word, point to the object, and remember both together. Point to a chair and say: This is a chair. A chair is at school."}, {"type": "definition", "term": "relate", "pronunciation": "/ri-LEIT/", "definition": "To match or connect a word with the thing it names, or to show how things belong together.", "example": "Relate the word sufuria with the cooking pot in the kitchen."}, {"type": "example", "title": "Worked example: naming classroom objects", "problem": "Look at the classroom picture. Name the objects, say their place, then describe one object.", "steps": ["Say the word and point: This is a desk. This is a chair. This is a chalkboard.", "Say the place: They belong at school, in the classroom.", "Describe one object: My desk is clean and strong."], "takeaway": "A strong answer names the object, gives its place, and adds a describing word."}, {"type": "markdown", "body": "## Places and their objects\n\n**At home:** bed, sufuria, cup, spoon, blanket, broom.\n\n**At school:** desk, chair, chalkboard, ruler, exercise book, pencil.\n\n**At the market:** mango, tomato, basket, banana, cloth, money.\n\n**At the hospital:** bed, thermometer, syringe, medicine, bandage, doctor."}, {"type": "diagram", "image_url": "lesson-media/tz/std4/en-place-chart.png", "caption": "Suggested visual: a four-column chart — Home, School, Market, Hospital — with a small drawing of one object under each heading.", "alt_text": "A chart with four columns labelled Home, School, Market and Hospital, each with a picture of a typical object."}, {"type": "checkpoint", "question": "A thermometer is used at the hospital. Which place does a thermometer belong to?", "options": ["At home", "At school", "At the hospital", "At the market"], "correct_index": 2, "explanation": "A thermometer measures body temperature, so it belongs at the hospital."}, {"type": "markdown", "body": "## Describing objects\n\nDescribing words tell us what an object is like: big, small, clean, broken, hot, cold, new, old.\n\n- The new bicycle is outside.\n- Mama bought fresh tomatoes at the market.\n- Please sit on a clean chair."}, {"type": "checkpoint", "question": "Which sentence describes an object correctly?", "options": ["The mango is sister.", "Sit on the chair quickly big.", "The big sufuria is in the kitchen.", "An is market the at hospital."], "correct_index": 2, "explanation": "The big sufuria is in the kitchen names the object, describes it, and gives its place."}, {"type": "summary", "title": "Lesson summary", "content": "Words name the objects around us. Objects belong to places: home, school, market and hospital. Describing words tell us what an object is like. A complete sentence can name an object, its place, and its description."}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 40,
  $$["Name at least four objects found at home, at school, at the market, and at the hospital", "Say which place each object belongs to", "Use new words in short, correct sentences", "Describe an object with one describing word (for example: a big sufuria, a clean desk)"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Name at least four objects from different places around home and school", "cognitive_level": "knowledge", "assessable": true, "assessment_evidence": "Formative matching and naming questions"}, {"id": "lo-2", "outcome": "State the place where an object belongs", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Place-matching and fill-in questions"}, {"id": "lo-3", "outcome": "Use vocabulary in short sentences and describe objects", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer sentence writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Picture-card naming in pairs", "activity_type": "pair", "estimated_minutes": 8, "learning_objective": "Name objects and their places aloud", "required_materials": "Picture cards of home, school, market and hospital objects", "instructions": "Partner A shows a card. Partner B says: This is a ___. It is at the ___. Swap roles and continue.", "expected_response": "Learners name each object and its correct place", "assessment_criteria": "Object names and places are spoken correctly"}, {"id": "act-2", "title": "Place chart sorting", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Sort objects into the places they belong to", "required_materials": "Exercise book or place chart (Home | School | Market | Hospital)", "instructions": "Write each object word under the correct place heading. There are four objects for each place.", "expected_response": "Words sorted into four place columns", "assessment_criteria": "At least three of four objects are in the correct place"}, {"id": "act-3", "title": "Describe an object for a friend", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Describe an object with a describing word", "required_materials": "One classroom object per pair", "instructions": "Partner A describes the object without naming it. Partner B guesses the object, then both write a sentence about it.", "expected_response": "Spoken description and one written sentence", "assessment_criteria": "Sentence names the object and uses a describing word correctly"}, {"id": "act-4", "title": "Home object hunt (extension)", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Apply vocabulary to objects at home", "required_materials": "Paper and pencil at home", "instructions": "Draw or list four objects at home. Label each with its English word and write one sentence about it.", "expected_response": "Labelled drawings or list with sentences", "assessment_criteria": "Words are spelled correctly and sentences are complete"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- LESSON 2 — Talking About Quantities (1.2a)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000002',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),
  'Talking About Quantities',
  'DEMO — Standard IV English. Learners use some, many, much and any correctly when talking about food and things at home, at school and at the market.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Talking About Quantities

## Introduction
At the market in Mbeya, Neema's mother buys mangoes for the family. She asks the seller some questions:

"Do you have **many** mangoes?"
"I want **some** tomatoes."
"Is there **much** water today?"
"We do not need **any** bananas today."

In this lesson you will learn to use the quantity words **some, many, much,** and **any** correctly, so you can talk about food and things like a confident English speaker.

## Learning objectives
By the end of this lesson, you will be able to:
- Use 'many' with things we can count (many mangoes, many books)
- Use 'much' with things we cannot count one by one (much water, much rice)
- Use 'some' to offer or talk about things that are there
- Use 'any' in questions and negative sentences, and ask for quantities politely

## Prerequisite knowledge
You can count numbers to 20 and name foods and drinks such as rice, water, milk and mangoes. You can say simple sentences such as "I like rice."

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
**Many** is for things we can count one by one: many pencils, many mangoes, many chairs.

**Much** is for things we cannot count one by one: much water, much milk, much rice, much sugar.

**Some** shows that there is a thing or things, but we do not say the exact number. We use some in positive sentences and when we offer something: "I have some money." "Would you like some tea?"

**Any** is used in questions and negative sentences: "Do you have any oranges?" "We do not have any milk."

Quick test before you speak:
1. Can I count it? (1, 2, 3...) → use **many** or **some/many** plurals.
2. Can I not count it? (water, rice, sugar) → use **much** or **some**.
3. Am I asking a question or saying "no"? → use **any**.

## Worked example
Mama: "Baraka, how many eggs are in the basket?"
Baraka: "There are **many** eggs, Mama."
Mama: "Good. And how much water is in the sufuria?"
Baraka: "There is **much** water, Mama."
Mama: "Do we have any rice for lunch?"
Baraka: "Yes, we have **some** rice, but we do not have **any** meat."
Notice: eggs are counted → many. Water cannot be counted by ones → much. Rice in a positive sentence → some. A question and a negative sentence → any.

## Guided practice
Work with a partner. Read each sentence and choose the correct quantity word. Say why you chose it.
1. There are ___ children in our class. (many / much)
2. Please drink ___ water. It is hot today. (some / any)
3. Do you have ___ sugar? (some / any)
4. We do not have ___ books. (many / any)
5. Baba bought ___ mangoes at the market. (some / any)

## Independent practice
1. Write two sentences about food at your home. Use **many** once and **much** once.
2. Write a question with **any** and a negative sentence with **any**.
3. Offer a drink to a friend using **some**: "Would you like some ___?"

## Lesson summary
- Many = things we can count (many mangoes).
- Much = things we cannot count one by one (much water).
- Some = positive sentences and offers (some tea).
- Any = questions and negative sentences (any money? not any rice).

## Real-life application
When you go to the shop in Moshi with your sister, ask politely: "Do you have any bread?" "I would like some milk." Quantity words help you buy exactly what your family needs.

## Suggested visual resources
- A market picture showing baskets of oranges (countable) and sacks and bottles of water and rice (uncountable).
- Two labelled columns on the board: "We can count it" (many) and "We cannot count it" (much).
- Real classroom objects to sort: pencils and books (many) versus water in a bottle (much).

## Optional extension activity
Visit a market stall picture in your mind: list five things you can count and five you cannot count. Write one sentence for each using many, much, some or any. Read your sentences to the class.
$body$,
  40,
  'en',
  'standard',
  'core_instruction',
  false,
  2,
  $$["Use 'many' with things we can count (many mangoes, many books)", "Use 'much' with things we cannot count one by one (much water, much rice)", "Use 'some' to offer or talk about things that are there", "Use 'any' in questions and negative sentences, and ask for quantities politely"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Use many with countable nouns and much with uncountable nouns", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative fill-in and matching questions"}, {"id": "lo-2", "outcome": "Use some in positive sentences and offers", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Use any in questions and negative sentences and ask for quantities politely", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer question writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nAt the market in Mbeya, Neema's mother buys mangoes for the family. She asks the seller:\n\n- \"Do you have **many** mangoes?\"\n- \"I want **some** tomatoes.\"\n- \"Is there **much** water today?\"\n- \"We do not need **any** bananas today.\"\n\nIn this lesson you will learn to use **some, many, much,** and **any** correctly."}, {"type": "definition", "term": "quantity", "pronunciation": "/KWON-ti-ti/", "definition": "How much or how many of something there is.", "example": "Quantity words tell us the amount: some rice, many eggs."}, {"type": "example", "title": "Worked example: many, much, some, any", "problem": "Baraka is helping his mother prepare lunch. Listen to their talk and notice the quantity words.", "steps": ["\"How many eggs are in the basket?\" — Eggs can be counted, so we say many eggs.", "\"How much water is in the sufuria?\" — Water cannot be counted by ones, so we say much water.", "\"Do we have any rice?\" — A question takes any. \"Yes, we have some rice\" — a positive sentence takes some."], "takeaway": "Countable → many. Uncountable → much. Positive/offer → some. Question or negative → any."}, {"type": "markdown", "body": "## The four quantity words\n\n**Many** — things we can count: many pencils, many mangoes, many chairs.\n\n**Much** — things we cannot count one by one: much water, much milk, much rice, much sugar.\n\n**Some** — positive sentences and offers: \"I have some money.\" \"Would you like some tea?\"\n\n**Any** — questions and negative sentences: \"Do you have any oranges?\" \"We do not have any milk.\""}, {"type": "checkpoint", "question": "There are ___ books on the teacher's desk. Which word is correct?", "options": ["much", "many", "any", "a"], "correct_index": 1, "explanation": "Books can be counted one by one, so we use many."}, {"type": "callout", "style": "note", "title": "Quick test", "content": "1. Can I count it? Use many.\n2. Can I not count it? Use much (or some).\n3. Am I asking or saying no? Use any."}, {"type": "markdown", "body": "## Asking politely at the shop\n\n- \"Do you have any bread?\"\n- \"I would like some milk, please.\"\n- \"How many oranges do you want?\"\n- \"How much rice do you need?\""}, {"type": "checkpoint", "question": "Which sentence is correct?", "options": ["Do you have some oranges?", "We do not have many water.", "I want any rice.", "There is much rice in the sack."], "correct_index": 3, "explanation": "Rice cannot be counted by ones, so much rice is correct. Questions use any, and water takes much, not many."}, {"type": "summary", "title": "Lesson summary", "content": "Many = things we can count (many mangoes). Much = things we cannot count one by one (much water). Some = positive sentences and offers (some tea). Any = questions and negative sentences (any money? not any rice)."}]$$::jsonb,
  $$[{"id": "act-1", "title": "Countable or uncountable sort", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Distinguish countable from uncountable nouns", "required_materials": "Word cards: mangoes, water, books, rice, chairs, milk, sugar, pencils", "instructions": "Sort the cards into two columns: many (countable) and much (uncountable). Read each pair aloud: many mangoes, much water.", "expected_response": "Two sorted columns with correct quantity words", "assessment_criteria": "At least seven of eight items placed correctly"}, {"id": "act-2", "title": "Market role-play", "activity_type": "pair", "estimated_minutes": 12, "learning_objective": "Use some, many, much and any in buying dialogue", "required_materials": "Pretend money and market picture cards", "instructions": "Partner A is the seller, Partner B is the buyer. Ask and answer questions using many, much, some and any.", "expected_response": "Short spoken dialogue using all four quantity words", "assessment_criteria": "Quantity words used correctly in speech"}, {"id": "act-3", "title": "Sentence completion", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Complete sentences with the correct quantity word", "required_materials": "Exercise book", "instructions": "Complete five sentences with some, many, much or any. Write a reason for each choice.", "expected_response": "Five completed sentences with reasons", "assessment_criteria": "Correct quantity words with sensible reasons"}, {"id": "act-4", "title": "Home food list (extension)", "activity_type": "individual", "estimated_minutes": 8, "learning_objective": "Apply quantity words to food at home", "required_materials": "Paper and pencil", "instructions": "List foods at home. Write one many sentence, one much sentence and one any question about them.", "expected_response": "Three sentences about home food", "assessment_criteria": "Correct quantity words used about real foods"}]$$::jsonb,
  'Formative fill-in/matching (lo-1, lo-2); end-of-lesson short answers assessed for correct quantity-word choice and polite asking (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000002', 1, 'Talking About Quantities', 'DEMO — Standard IV English. Learners use some, many, much and any correctly when talking about food and things at home, at school and at the market.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Talking About Quantities

## Introduction
At the market in Mbeya, Neema's mother buys mangoes for the family. She asks the seller some questions:

"Do you have **many** mangoes?"
"I want **some** tomatoes."
"Is there **much** water today?"
"We do not need **any** bananas today."

In this lesson you will learn to use the quantity words **some, many, much,** and **any** correctly, so you can talk about food and things like a confident English speaker.

## Learning objectives
By the end of this lesson, you will be able to:
- Use 'many' with things we can count (many mangoes, many books)
- Use 'much' with things we cannot count one by one (much water, much rice)
- Use 'some' to offer or talk about things that are there
- Use 'any' in questions and negative sentences, and ask for quantities politely

## Prerequisite knowledge
You can count numbers to 20 and name foods and drinks such as rice, water, milk and mangoes. You can say simple sentences such as "I like rice."

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
**Many** is for things we can count one by one: many pencils, many mangoes, many chairs.

**Much** is for things we cannot count one by one: much water, much milk, much rice, much sugar.

**Some** shows that there is a thing or things, but we do not say the exact number. We use some in positive sentences and when we offer something: "I have some money." "Would you like some tea?"

**Any** is used in questions and negative sentences: "Do you have any oranges?" "We do not have any milk."

Quick test before you speak:
1. Can I count it? (1, 2, 3...) → use **many** or **some/many** plurals.
2. Can I not count it? (water, rice, sugar) → use **much** or **some**.
3. Am I asking a question or saying "no"? → use **any**.

## Worked example
Mama: "Baraka, how many eggs are in the basket?"
Baraka: "There are **many** eggs, Mama."
Mama: "Good. And how much water is in the sufuria?"
Baraka: "There is **much** water, Mama."
Mama: "Do we have any rice for lunch?"
Baraka: "Yes, we have **some** rice, but we do not have **any** meat."
Notice: eggs are counted → many. Water cannot be counted by ones → much. Rice in a positive sentence → some. A question and a negative sentence → any.

## Guided practice
Work with a partner. Read each sentence and choose the correct quantity word. Say why you chose it.
1. There are ___ children in our class. (many / much)
2. Please drink ___ water. It is hot today. (some / any)
3. Do you have ___ sugar? (some / any)
4. We do not have ___ books. (many / any)
5. Baba bought ___ mangoes at the market. (some / any)

## Independent practice
1. Write two sentences about food at your home. Use **many** once and **much** once.
2. Write a question with **any** and a negative sentence with **any**.
3. Offer a drink to a friend using **some**: "Would you like some ___?"

## Lesson summary
- Many = things we can count (many mangoes).
- Much = things we cannot count one by one (much water).
- Some = positive sentences and offers (some tea).
- Any = questions and negative sentences (any money? not any rice).

## Real-life application
When you go to the shop in Moshi with your sister, ask politely: "Do you have any bread?" "I would like some milk." Quantity words help you buy exactly what your family needs.

## Suggested visual resources
- A market picture showing baskets of oranges (countable) and sacks and bottles of water and rice (uncountable).
- Two labelled columns on the board: "We can count it" (many) and "We cannot count it" (much).
- Real classroom objects to sort: pencils and books (many) versus water in a bottle (much).

## Optional extension activity
Visit a market stall picture in your mind: list five things you can count and five you cannot count. Write one sentence for each using many, much, some or any. Read your sentences to the class.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nAt the market in Mbeya, Neema's mother buys mangoes for the family. She asks the seller:\n\n- \"Do you have **many** mangoes?\"\n- \"I want **some** tomatoes.\"\n- \"Is there **much** water today?\"\n- \"We do not need **any** bananas today.\"\n\nIn this lesson you will learn to use **some, many, much,** and **any** correctly."}, {"type": "definition", "term": "quantity", "pronunciation": "/KWON-ti-ti/", "definition": "How much or how many of something there is.", "example": "Quantity words tell us the amount: some rice, many eggs."}, {"type": "example", "title": "Worked example: many, much, some, any", "problem": "Baraka is helping his mother prepare lunch. Listen to their talk and notice the quantity words.", "steps": ["\"How many eggs are in the basket?\" — Eggs can be counted, so we say many eggs.", "\"How much water is in the sufuria?\" — Water cannot be counted by ones, so we say much water.", "\"Do we have any rice?\" — A question takes any. \"Yes, we have some rice\" — a positive sentence takes some."], "takeaway": "Countable → many. Uncountable → much. Positive/offer → some. Question or negative → any."}, {"type": "markdown", "body": "## The four quantity words\n\n**Many** — things we can count: many pencils, many mangoes, many chairs.\n\n**Much** — things we cannot count one by one: much water, much milk, much rice, much sugar.\n\n**Some** — positive sentences and offers: \"I have some money.\" \"Would you like some tea?\"\n\n**Any** — questions and negative sentences: \"Do you have any oranges?\" \"We do not have any milk.\""}, {"type": "checkpoint", "question": "There are ___ books on the teacher's desk. Which word is correct?", "options": ["much", "many", "any", "a"], "correct_index": 1, "explanation": "Books can be counted one by one, so we use many."}, {"type": "callout", "style": "note", "title": "Quick test", "content": "1. Can I count it? Use many.\n2. Can I not count it? Use much (or some).\n3. Am I asking or saying no? Use any."}, {"type": "markdown", "body": "## Asking politely at the shop\n\n- \"Do you have any bread?\"\n- \"I would like some milk, please.\"\n- \"How many oranges do you want?\"\n- \"How much rice do you need?\""}, {"type": "checkpoint", "question": "Which sentence is correct?", "options": ["Do you have some oranges?", "We do not have many water.", "I want any rice.", "There is much rice in the sack."], "correct_index": 3, "explanation": "Rice cannot be counted by ones, so much rice is correct. Questions use any, and water takes much, not many."}, {"type": "summary", "title": "Lesson summary", "content": "Many = things we can count (many mangoes). Much = things we cannot count one by one (much water). Some = positive sentences and offers (some tea). Any = questions and negative sentences (any money? not any rice)."}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 40,
  $$["Use 'many' with things we can count (many mangoes, many books)", "Use 'much' with things we cannot count one by one (much water, much rice)", "Use 'some' to offer or talk about things that are there", "Use 'any' in questions and negative sentences, and ask for quantities politely"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Use many with countable nouns and much with uncountable nouns", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative fill-in and matching questions"}, {"id": "lo-2", "outcome": "Use some in positive sentences and offers", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Use any in questions and negative sentences and ask for quantities politely", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer question writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Countable or uncountable sort", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Distinguish countable from uncountable nouns", "required_materials": "Word cards: mangoes, water, books, rice, chairs, milk, sugar, pencils", "instructions": "Sort the cards into two columns: many (countable) and much (uncountable). Read each pair aloud: many mangoes, much water.", "expected_response": "Two sorted columns with correct quantity words", "assessment_criteria": "At least seven of eight items placed correctly"}, {"id": "act-2", "title": "Market role-play", "activity_type": "pair", "estimated_minutes": 12, "learning_objective": "Use some, many, much and any in buying dialogue", "required_materials": "Pretend money and market picture cards", "instructions": "Partner A is the seller, Partner B is the buyer. Ask and answer questions using many, much, some and any.", "expected_response": "Short spoken dialogue using all four quantity words", "assessment_criteria": "Quantity words used correctly in speech"}, {"id": "act-3", "title": "Sentence completion", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Complete sentences with the correct quantity word", "required_materials": "Exercise book", "instructions": "Complete five sentences with some, many, much or any. Write a reason for each choice.", "expected_response": "Five completed sentences with reasons", "assessment_criteria": "Correct quantity words with sensible reasons"}, {"id": "act-4", "title": "Home food list (extension)", "activity_type": "individual", "estimated_minutes": 8, "learning_objective": "Apply quantity words to food at home", "required_materials": "Paper and pencil", "instructions": "List foods at home. Write one many sentence, one much sentence and one any question about them.", "expected_response": "Three sentences about home food", "assessment_criteria": "Correct quantity words used about real foods"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- LESSON 3 — Prepositions of Place and Time (1.2b)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000003',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),
  'Prepositions of Place and Time',
  'DEMO — Standard IV English. Learners say where things are and when things happen using in, at, on, under, inside, outside, over and near.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Prepositions of Place and Time

## Introduction
Amina is looking for her exercise book. She asks her brother:

"Where is my book?"
"It is **in** your school bag."
"Is it **on** the desk?"
"No, it is **under** the desk, **near** your chair."

Place words help us say exactly where things are. Time words help us say when things happen. In this lesson you will learn to use **in, at, on, under, inside, outside, over,** and **near** to talk about places and times in your daily life.

## Learning objectives
By the end of this lesson, you will be able to:
- Say where things are using prepositions of place: in, at, on, under, inside, outside, over, near
- Say when things happen using prepositions of time: in the morning, at noon, on Monday
- Describe the position of objects in a picture or classroom
- Ask and answer questions about place and time

## Prerequisite knowledge
You know classroom objects and places such as desk, chair, school and home. You can say simple sentences such as "The book is here."

## Estimated learning time
About 45 minutes, including the practice activities.

## Teaching explanation
A **preposition of place** shows where something is.
- **in** — inside a closed place or thing: in the box, in the classroom, in the bag.
- **at** — a point or a place for a purpose: at school, at home, at the market, at the door.
- **on** — on top of a surface: on the desk, on the table, on the floor.
- **under** — below something: under the chair, under the tree.
- **inside / outside** — in or out of a closed space: inside the house, outside the classroom.
- **over** — above something, often moving above it: the bridge is over the river; the bird flew over the school.
- **near** — close to something: near the door, near my friend.

A **preposition of time** shows when something happens.
- **in** the morning / afternoon / evening; **in** January; **in** 2026.
- **at** noon, **at** night, **at** 7 o'clock.
- **on** Monday, **on** Tuesday, **on** my birthday.

## Worked example
Look at the classroom picture. Where is each thing?
1. The chalkboard is **on** the wall.
2. The books are **in** the school bags.
3. The ball is **under** the desk.
4. The children are **outside** the classroom.
5. The clock is **over** the door.
6. Amina sits **near** the window.

Now time:
- We learn English **in** the morning.
- We eat lunch **at** noon.
- Our sports day is **on** Friday.

## Guided practice
Work with a partner. Look around the classroom and say where things are.
- "The ruler is on the desk."
- "My bag is under the chair."
- "The teacher is near the chalkboard."
Take turns. Then answer: Where do you sit? When do you eat lunch?

## Independent practice
1. Draw a simple room. Write four sentences saying where things are.
2. Complete: "I go to school ___ Monday. We play ___ the afternoon. Assembly is ___ 7:30."
3. Describe where three objects are in your classroom, using under, near and inside.

## Lesson summary
- Place: in (in the bag), at (at school), on (on the desk), under (under the chair), inside/outside, over (over the door), near (near the window).
- Time: in the morning, at noon, on Monday.
- Days take on; months and parts of the day take in; clock times take at.

## Real-life application
Tell your mother where things are at home: "The keys are on the table. The shoes are under the bed." And say your daily times: "We have English on Tuesday morning." Place and time words make your English clear and helpful.

## Suggested visual resources
- A classroom picture with a desk, chair, bag, door and window for learners to describe.
- A simple house or school-ground drawing showing inside, outside, over and under.
- A weekly timetable to practise on Monday, in the morning, at noon.

## Optional extension activity
Draw your bedroom or your school yard. Write five sentences about where things are, using five different place words. Read them to a friend and let them draw what you describe.
$body$,
  45,
  'en',
  'standard',
  'core_instruction',
  false,
  3,
  $$["Say where things are using prepositions of place: in, at, on, under, inside, outside, over, near", "Say when things happen using prepositions of time: in the morning, at noon, on Monday", "Describe the position of objects in a picture or classroom", "Ask and answer questions about place and time"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Describe where things are using prepositions of place", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative picture description questions"}, {"id": "lo-2", "outcome": "Say when things happen using prepositions of time", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Fill-in time questions"}, {"id": "lo-3", "outcome": "Ask and answer questions about place and time", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer question writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nAmina is looking for her exercise book. She asks her brother:\n\n- \"Where is my book?\"\n- \"It is **in** your school bag.\"\n- \"Is it **on** the desk?\"\n- \"No, it is **under** the desk, **near** your chair.\"\n\nPlace words help us say exactly where things are. Time words help us say when things happen."}, {"type": "definition", "term": "preposition of place", "pronunciation": "/pre-po-ZI-shun/", "definition": "A word that shows where something is, such as in, at, on, under, inside, outside, over and near.", "example": "The book is on the desk. The ball is under the chair."}, {"type": "example", "title": "Worked example: describing a classroom picture", "problem": "Look at the classroom picture. Where is each thing?", "steps": ["The chalkboard is **on** the wall.", "The books are **in** the school bags. The ball is **under** the desk.", "The clock is **over** the door. Amina sits **near** the window."], "takeaway": "Each sentence uses a different place word to show position clearly."}, {"type": "markdown", "body": "## Place words\n\n- **in** — in the box, in the classroom, in the bag\n- **at** — at school, at home, at the market\n- **on** — on the desk, on the table, on the floor\n- **under** — under the chair, under the tree\n- **inside / outside** — inside the house, outside the classroom\n- **over** — the bridge is over the river\n- **near** — near the door, near my friend"}, {"type": "checkpoint", "question": "The ball is ___ the desk. It is below the desk. Which word fits?", "options": ["on", "under", "near", "over"], "correct_index": 1, "explanation": "Below something is under. The ball is under the desk."}, {"type": "markdown", "body": "## Time words\n\n- **in** the morning / afternoon / evening; in January; in 2026\n- **at** noon, at night, at 7 o'clock\n- **on** Monday, on Tuesday, on my birthday"}, {"type": "callout", "style": "note", "title": "Remember", "content": "Days take ON (on Friday). Months and parts of the day take IN (in June, in the evening). Clock times take AT (at 7:30)."}, {"type": "checkpoint", "question": "Our sports day is ___ Friday. Which word is correct?", "options": ["in", "at", "on", "under"], "correct_index": 2, "explanation": "Days of the week take on: on Friday."}, {"type": "summary", "title": "Lesson summary", "content": "Place: in (in the bag), at (at school), on (on the desk), under (under the chair), inside/outside, over (over the door), near (near the window). Time: in the morning, at noon, on Monday. Days take on; months and parts of the day take in; clock times take at."}]$$::jsonb,
  $$[{"id": "act-1", "title": "Classroom position hunt", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use prepositions of place about the real classroom", "required_materials": "Classroom objects: bag, book, ruler, chair, desk", "instructions": "Partner A hides an object. Partner B asks: Where is it? Partner A answers with in, on, under, near, inside or outside. Swap roles.", "expected_response": "Spoken questions and answers about real positions", "assessment_criteria": "Correct place words used in speech"}, {"id": "act-2", "title": "Picture description", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Describe positions in a picture", "required_materials": "Classroom or home picture", "instructions": "Write four sentences saying where things are in the picture. Use four different place words.", "expected_response": "Four written position sentences", "assessment_criteria": "Place words match the picture"}, {"id": "act-3", "title": "My timetable talk", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use prepositions of time about the school day", "required_materials": "Class timetable", "instructions": "Ask and answer: When do we learn English? When do we eat lunch? Use in, at and on.", "expected_response": "Spoken time answers", "assessment_criteria": "Correct time prepositions used"}, {"id": "act-4", "title": "Draw and describe (extension)", "activity_type": "individual", "estimated_minutes": 13, "learning_objective": "Combine place and time words in a drawing description", "required_materials": "Paper and pencils", "instructions": "Draw your bedroom or school yard. Write five sentences about where things are and one sentence about when you are there.", "expected_response": "Drawing with five place sentences and one time sentence", "assessment_criteria": "Varied prepositions used accurately"}]$$::jsonb,
  'Formative picture/fill-in questions (lo-1, lo-2); end-of-lesson short answers assessed for accurate place and time prepositions in questions and sentences (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000003', 1, 'Prepositions of Place and Time', 'DEMO — Standard IV English. Learners say where things are and when things happen using in, at, on, under, inside, outside, over and near.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Prepositions of Place and Time

## Introduction
Amina is looking for her exercise book. She asks her brother:

"Where is my book?"
"It is **in** your school bag."
"Is it **on** the desk?"
"No, it is **under** the desk, **near** your chair."

Place words help us say exactly where things are. Time words help us say when things happen. In this lesson you will learn to use **in, at, on, under, inside, outside, over,** and **near** to talk about places and times in your daily life.

## Learning objectives
By the end of this lesson, you will be able to:
- Say where things are using prepositions of place: in, at, on, under, inside, outside, over, near
- Say when things happen using prepositions of time: in the morning, at noon, on Monday
- Describe the position of objects in a picture or classroom
- Ask and answer questions about place and time

## Prerequisite knowledge
You know classroom objects and places such as desk, chair, school and home. You can say simple sentences such as "The book is here."

## Estimated learning time
About 45 minutes, including the practice activities.

## Teaching explanation
A **preposition of place** shows where something is.
- **in** — inside a closed place or thing: in the box, in the classroom, in the bag.
- **at** — a point or a place for a purpose: at school, at home, at the market, at the door.
- **on** — on top of a surface: on the desk, on the table, on the floor.
- **under** — below something: under the chair, under the tree.
- **inside / outside** — in or out of a closed space: inside the house, outside the classroom.
- **over** — above something, often moving above it: the bridge is over the river; the bird flew over the school.
- **near** — close to something: near the door, near my friend.

A **preposition of time** shows when something happens.
- **in** the morning / afternoon / evening; **in** January; **in** 2026.
- **at** noon, **at** night, **at** 7 o'clock.
- **on** Monday, **on** Tuesday, **on** my birthday.

## Worked example
Look at the classroom picture. Where is each thing?
1. The chalkboard is **on** the wall.
2. The books are **in** the school bags.
3. The ball is **under** the desk.
4. The children are **outside** the classroom.
5. The clock is **over** the door.
6. Amina sits **near** the window.

Now time:
- We learn English **in** the morning.
- We eat lunch **at** noon.
- Our sports day is **on** Friday.

## Guided practice
Work with a partner. Look around the classroom and say where things are.
- "The ruler is on the desk."
- "My bag is under the chair."
- "The teacher is near the chalkboard."
Take turns. Then answer: Where do you sit? When do you eat lunch?

## Independent practice
1. Draw a simple room. Write four sentences saying where things are.
2. Complete: "I go to school ___ Monday. We play ___ the afternoon. Assembly is ___ 7:30."
3. Describe where three objects are in your classroom, using under, near and inside.

## Lesson summary
- Place: in (in the bag), at (at school), on (on the desk), under (under the chair), inside/outside, over (over the door), near (near the window).
- Time: in the morning, at noon, on Monday.
- Days take on; months and parts of the day take in; clock times take at.

## Real-life application
Tell your mother where things are at home: "The keys are on the table. The shoes are under the bed." And say your daily times: "We have English on Tuesday morning." Place and time words make your English clear and helpful.

## Suggested visual resources
- A classroom picture with a desk, chair, bag, door and window for learners to describe.
- A simple house or school-ground drawing showing inside, outside, over and under.
- A weekly timetable to practise on Monday, in the morning, at noon.

## Optional extension activity
Draw your bedroom or your school yard. Write five sentences about where things are, using five different place words. Read them to a friend and let them draw what you describe.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nAmina is looking for her exercise book. She asks her brother:\n\n- \"Where is my book?\"\n- \"It is **in** your school bag.\"\n- \"Is it **on** the desk?\"\n- \"No, it is **under** the desk, **near** your chair.\"\n\nPlace words help us say exactly where things are. Time words help us say when things happen."}, {"type": "definition", "term": "preposition of place", "pronunciation": "/pre-po-ZI-shun/", "definition": "A word that shows where something is, such as in, at, on, under, inside, outside, over and near.", "example": "The book is on the desk. The ball is under the chair."}, {"type": "example", "title": "Worked example: describing a classroom picture", "problem": "Look at the classroom picture. Where is each thing?", "steps": ["The chalkboard is **on** the wall.", "The books are **in** the school bags. The ball is **under** the desk.", "The clock is **over** the door. Amina sits **near** the window."], "takeaway": "Each sentence uses a different place word to show position clearly."}, {"type": "markdown", "body": "## Place words\n\n- **in** — in the box, in the classroom, in the bag\n- **at** — at school, at home, at the market\n- **on** — on the desk, on the table, on the floor\n- **under** — under the chair, under the tree\n- **inside / outside** — inside the house, outside the classroom\n- **over** — the bridge is over the river\n- **near** — near the door, near my friend"}, {"type": "checkpoint", "question": "The ball is ___ the desk. It is below the desk. Which word fits?", "options": ["on", "under", "near", "over"], "correct_index": 1, "explanation": "Below something is under. The ball is under the desk."}, {"type": "markdown", "body": "## Time words\n\n- **in** the morning / afternoon / evening; in January; in 2026\n- **at** noon, at night, at 7 o'clock\n- **on** Monday, on Tuesday, on my birthday"}, {"type": "callout", "style": "note", "title": "Remember", "content": "Days take ON (on Friday). Months and parts of the day take IN (in June, in the evening). Clock times take AT (at 7:30)."}, {"type": "checkpoint", "question": "Our sports day is ___ Friday. Which word is correct?", "options": ["in", "at", "on", "under"], "correct_index": 2, "explanation": "Days of the week take on: on Friday."}, {"type": "summary", "title": "Lesson summary", "content": "Place: in (in the bag), at (at school), on (on the desk), under (under the chair), inside/outside, over (over the door), near (near the window). Time: in the morning, at noon, on Monday. Days take on; months and parts of the day take in; clock times take at."}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 45,
  $$["Say where things are using prepositions of place: in, at, on, under, inside, outside, over, near", "Say when things happen using prepositions of time: in the morning, at noon, on Monday", "Describe the position of objects in a picture or classroom", "Ask and answer questions about place and time"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Describe where things are using prepositions of place", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative picture description questions"}, {"id": "lo-2", "outcome": "Say when things happen using prepositions of time", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Fill-in time questions"}, {"id": "lo-3", "outcome": "Ask and answer questions about place and time", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer question writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Classroom position hunt", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use prepositions of place about the real classroom", "required_materials": "Classroom objects: bag, book, ruler, chair, desk", "instructions": "Partner A hides an object. Partner B asks: Where is it? Partner A answers with in, on, under, near, inside or outside. Swap roles.", "expected_response": "Spoken questions and answers about real positions", "assessment_criteria": "Correct place words used in speech"}, {"id": "act-2", "title": "Picture description", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Describe positions in a picture", "required_materials": "Classroom or home picture", "instructions": "Write four sentences saying where things are in the picture. Use four different place words.", "expected_response": "Four written position sentences", "assessment_criteria": "Place words match the picture"}, {"id": "act-3", "title": "My timetable talk", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use prepositions of time about the school day", "required_materials": "Class timetable", "instructions": "Ask and answer: When do we learn English? When do we eat lunch? Use in, at and on.", "expected_response": "Spoken time answers", "assessment_criteria": "Correct time prepositions used"}, {"id": "act-4", "title": "Draw and describe (extension)", "activity_type": "individual", "estimated_minutes": 13, "learning_objective": "Combine place and time words in a drawing description", "required_materials": "Paper and pencils", "instructions": "Draw your bedroom or school yard. Write five sentences about where things are and one sentence about when you are there.", "expected_response": "Drawing with five place sentences and one time sentence", "assessment_criteria": "Varied prepositions used accurately"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- LESSON 4 — Talking About Past Events (1.2c)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000004',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),
  'Talking About Past Events',
  'DEMO — Standard IV English. Learners talk about finished past events with the simple past tense and describe background actions with the past continuous tense.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Talking About Past Events

## Introduction
Yesterday, Juma went to visit his grandmother in Kibaha. Listen to his story:

"Yesterday I **visited** my grandmother. We **ate** sweet potatoes. I **played** with my cousin. While I **was playing**, it **rained** heavily. We **drank** hot tea and **listened** to a story."

Words like visited, ate and played tell us about things that finished in the past. In this lesson you will learn to talk about past events with the **simple past tense** and to describe actions that were happening with the **past continuous tense**.

## Learning objectives
By the end of this lesson, you will be able to:
- Talk about finished events using the simple past tense (walked, played, visited)
- Use common irregular past forms: went, saw, ate, drank, took, came
- Describe an action that was happening using the past continuous (was playing, were reading)
- Ask and answer questions about past events

## Prerequisite knowledge
You can say what you do every day (I play, she reads) and you know action words such as go, play, eat and read.

## Estimated learning time
About 45 minutes, including the practice activities.

## Teaching explanation
The **simple past tense** talks about actions that finished at a specific time in the past: yesterday, last week, last month.

**Regular verbs** add -ed: play → played, visit → visited, listen → listened, rain → rained, watch → watched. Watch the spelling: carry → carried (y becomes i), stop → stopped (double the last letter).

**Irregular verbs** change their form. Learn these common ones by heart:
go → **went**, see → **saw**, eat → **ate**, drink → **drank**, take → **took**, come → **came**, buy → **bought**, run → **ran**, sing → **sang**, write → **wrote**.

The **past continuous tense** describes an action that was happening at a moment in the past. Use **was** (I/he/she/it) or **were** (you/we/they) + verb-ing:
- I **was playing** when it rained.
- They **were reading** at noon.
- While Mama **was cooking**, Baraka **ate** an orange.

Questions: **Did** you visit Kibaha? Yes, I did. / No, I did not. After did, use the base verb: Did you **ate**? (not: did you ate).

## Worked example
Juma's yesterday story — put the verbs in the past:
1. Juma (visit) his grandmother. → Juma **visited** his grandmother. (visit + ed)
2. They (eat) sweet potatoes. → They **ate** sweet potatoes. (irregular)
3. While Juma (play), it (rain). → While Juma **was playing**, it **rained**. (background action = was playing; finished action = rained)
4. Mama (drink) tea. → Mama **drank** tea. (irregular)

## Guided practice
Work with a partner. Ask and answer about yesterday.
Partner A: "What did you do yesterday?"
Partner B answers with a true sentence: "I played football. I ate ugali. I was reading a story book when my sister came."
Then swap and ask about the weekend.

## Independent practice
1. Write three sentences about what you did yesterday. Use two regular past verbs and one irregular verb.
2. Complete: "While I ___ (read), my friend ___ (sing)."
3. Write two questions with Did and answer them.

## Lesson summary
- Simple past = finished past actions: played, visited, watched.
- Irregular past forms must be learnt: went, saw, ate, drank, took.
- Past continuous = was/were + verb-ing for actions in progress.
- Questions use Did + base verb: Did you eat?

## Real-life application
Tell your family what happened at school today using past verbs: "We sang. We played. I wrote a letter." Talking about your day in the past tense helps others understand your story clearly.

## Suggested visual resources
- A timeline on the board: Today → Yesterday → Last week, with example verbs under each point.
- Picture sequence of Juma's visit (arrival, meal, rain, story) for learners to narrate.
- Verb cards: base form on one side, past form on the other, for a matching game.

## Optional extension activity
Write a short paragraph about last weekend. Use at least five past verbs, including one irregular verb and one was/were + -ing sentence. Read it to the class.
$body$,
  45,
  'en',
  'standard',
  'core_instruction',
  false,
  4,
  $$["Talk about finished events using the simple past tense (walked, played, visited)", "Use common irregular past forms: went, saw, ate, drank, took, came", "Describe an action that was happening using the past continuous (was playing, were reading)", "Ask and answer questions about past events"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Use regular and irregular simple past forms to talk about finished events", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative verb-form questions"}, {"id": "lo-2", "outcome": "Describe background actions with was/were + verb-ing", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Ask and answer questions about past events with Did", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer past-event writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nYesterday, Juma visited his grandmother in Kibaha. \"We **ate** sweet potatoes. I **played** with my cousin. While I **was playing**, it **rained**. We **drank** hot tea.\"\n\nWords like visited, ate and played tell us about things that finished in the past. In this lesson you will learn the **simple past tense** and the **past continuous tense**."}, {"type": "definition", "term": "simple past tense", "pronunciation": "/SIM-pul past tens/", "definition": "The form of a verb used for actions that finished in the past, such as yesterday.", "example": "We played football yesterday. Mama bought rice last week."}, {"type": "example", "title": "Worked example: Juma's yesterday story", "problem": "Put the verbs in the past tense.", "steps": ["Juma (visit) his grandmother. → Juma **visited** his grandmother. (add -ed)", "They (eat) sweet potatoes. → They **ate** sweet potatoes. (irregular verb)", "While Juma (play), it (rain). → While Juma **was playing**, it **rained**. (was playing = background; rained = finished action)"], "takeaway": "Regular verbs add -ed. Irregular verbs change form. Did + base verb makes questions."}, {"type": "markdown", "body": "## Regular and irregular past verbs\n\n**Regular** (add -ed): play → played, visit → visited, listen → listened, watch → watched, carry → carried, stop → stopped.\n\n**Irregular** (learn by heart): go → went, see → saw, eat → ate, drink → drank, take → took, come → came, buy → bought, run → ran, sing → sang, write → wrote."}, {"type": "checkpoint", "question": "Which is the correct past form of 'eat'?", "options": ["eated", "eating", "ate", "eats"], "correct_index": 2, "explanation": "Eat is irregular. Its past form is ate."}, {"type": "markdown", "body": "## Past continuous: was/were + verb-ing\n\nUse was (I/he/she/it) or were (you/we/they) + verb-ing for an action that was happening:\n\n- I **was playing** when it rained.\n- They **were reading** at noon.\n- While Mama was cooking, Baraka ate an orange."}, {"type": "checkpoint", "question": "While I ___ reading, my friend sang. Which word completes the sentence?", "options": ["was", "is", "did", "do"], "correct_index": 0, "explanation": "A background action in the past uses was + verb-ing: I was reading."}, {"type": "callout", "style": "note", "title": "Questions with Did", "content": "Did you visit Kibaha? After did, use the base verb: Did you eat? (not: did you ate)."}, {"type": "summary", "title": "Lesson summary", "content": "Simple past = finished past actions: played, visited, watched. Irregular past forms must be learnt: went, saw, ate, drank, took. Past continuous = was/were + verb-ing for actions in progress. Questions use Did + base verb: Did you eat?"}]$$::jsonb,
  $$[{"id": "act-1", "title": "Verb card matching game", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Match base verbs with their past forms", "required_materials": "Verb cards: go/went, play/played, see/saw, eat/ate, visit/visited, drink/drank", "instructions": "Spread the cards face down. Partner A turns two cards. If they match (go — went), Partner A reads a sentence with the past verb. Continue until all cards are matched.", "expected_response": "Matched verb pairs with spoken sentences", "assessment_criteria": "Correct past forms spoken in sentences"}, {"id": "act-2", "title": "Yesterday interview", "activity_type": "pair", "estimated_minutes": 12, "learning_objective": "Ask and answer about past events", "required_materials": "No materials needed", "instructions": "Partner A asks: What did you do yesterday? Partner B answers truthfully. Include one was/were + -ing sentence. Swap roles.", "expected_response": "Short spoken past narrative", "assessment_criteria": "Past verbs and Did questions used correctly"}, {"id": "act-3", "title": "While-sentences completion", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Combine past continuous background with simple past events", "required_materials": "Exercise book", "instructions": "Complete three sentences: While I was reading, ... / They were playing when ... / Mama was cooking while ...", "expected_response": "Three while-sentences", "assessment_criteria": "Was/were + -ing and simple past used correctly"}, {"id": "act-4", "title": "My weekend paragraph (extension)", "activity_type": "individual", "estimated_minutes": 13, "learning_objective": "Write about past events in a paragraph", "required_materials": "Exercise book", "instructions": "Write a paragraph about last weekend. Use at least five past verbs, one irregular verb and one while-sentence.", "expected_response": "Short written paragraph", "assessment_criteria": "Varied past verbs used accurately"}]$$::jsonb,
  'Formative verb-form questions (lo-1, lo-2); end-of-lesson short answers assessed for simple past accuracy, past continuous use, and Did questions (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000004', 1, 'Talking About Past Events', 'DEMO — Standard IV English. Learners talk about finished past events with the simple past tense and describe background actions with the past continuous tense.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Talking About Past Events

## Introduction
Yesterday, Juma went to visit his grandmother in Kibaha. Listen to his story:

"Yesterday I **visited** my grandmother. We **ate** sweet potatoes. I **played** with my cousin. While I **was playing**, it **rained** heavily. We **drank** hot tea and **listened** to a story."

Words like visited, ate and played tell us about things that finished in the past. In this lesson you will learn to talk about past events with the **simple past tense** and to describe actions that were happening with the **past continuous tense**.

## Learning objectives
By the end of this lesson, you will be able to:
- Talk about finished events using the simple past tense (walked, played, visited)
- Use common irregular past forms: went, saw, ate, drank, took, came
- Describe an action that was happening using the past continuous (was playing, were reading)
- Ask and answer questions about past events

## Prerequisite knowledge
You can say what you do every day (I play, she reads) and you know action words such as go, play, eat and read.

## Estimated learning time
About 45 minutes, including the practice activities.

## Teaching explanation
The **simple past tense** talks about actions that finished at a specific time in the past: yesterday, last week, last month.

**Regular verbs** add -ed: play → played, visit → visited, listen → listened, rain → rained, watch → watched. Watch the spelling: carry → carried (y becomes i), stop → stopped (double the last letter).

**Irregular verbs** change their form. Learn these common ones by heart:
go → **went**, see → **saw**, eat → **ate**, drink → **drank**, take → **took**, come → **came**, buy → **bought**, run → **ran**, sing → **sang**, write → **wrote**.

The **past continuous tense** describes an action that was happening at a moment in the past. Use **was** (I/he/she/it) or **were** (you/we/they) + verb-ing:
- I **was playing** when it rained.
- They **were reading** at noon.
- While Mama **was cooking**, Baraka **ate** an orange.

Questions: **Did** you visit Kibaha? Yes, I did. / No, I did not. After did, use the base verb: Did you **ate**? (not: did you ate).

## Worked example
Juma's yesterday story — put the verbs in the past:
1. Juma (visit) his grandmother. → Juma **visited** his grandmother. (visit + ed)
2. They (eat) sweet potatoes. → They **ate** sweet potatoes. (irregular)
3. While Juma (play), it (rain). → While Juma **was playing**, it **rained**. (background action = was playing; finished action = rained)
4. Mama (drink) tea. → Mama **drank** tea. (irregular)

## Guided practice
Work with a partner. Ask and answer about yesterday.
Partner A: "What did you do yesterday?"
Partner B answers with a true sentence: "I played football. I ate ugali. I was reading a story book when my sister came."
Then swap and ask about the weekend.

## Independent practice
1. Write three sentences about what you did yesterday. Use two regular past verbs and one irregular verb.
2. Complete: "While I ___ (read), my friend ___ (sing)."
3. Write two questions with Did and answer them.

## Lesson summary
- Simple past = finished past actions: played, visited, watched.
- Irregular past forms must be learnt: went, saw, ate, drank, took.
- Past continuous = was/were + verb-ing for actions in progress.
- Questions use Did + base verb: Did you eat?

## Real-life application
Tell your family what happened at school today using past verbs: "We sang. We played. I wrote a letter." Talking about your day in the past tense helps others understand your story clearly.

## Suggested visual resources
- A timeline on the board: Today → Yesterday → Last week, with example verbs under each point.
- Picture sequence of Juma's visit (arrival, meal, rain, story) for learners to narrate.
- Verb cards: base form on one side, past form on the other, for a matching game.

## Optional extension activity
Write a short paragraph about last weekend. Use at least five past verbs, including one irregular verb and one was/were + -ing sentence. Read it to the class.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nYesterday, Juma visited his grandmother in Kibaha. \"We **ate** sweet potatoes. I **played** with my cousin. While I **was playing**, it **rained**. We **drank** hot tea.\"\n\nWords like visited, ate and played tell us about things that finished in the past. In this lesson you will learn the **simple past tense** and the **past continuous tense**."}, {"type": "definition", "term": "simple past tense", "pronunciation": "/SIM-pul past tens/", "definition": "The form of a verb used for actions that finished in the past, such as yesterday.", "example": "We played football yesterday. Mama bought rice last week."}, {"type": "example", "title": "Worked example: Juma's yesterday story", "problem": "Put the verbs in the past tense.", "steps": ["Juma (visit) his grandmother. → Juma **visited** his grandmother. (add -ed)", "They (eat) sweet potatoes. → They **ate** sweet potatoes. (irregular verb)", "While Juma (play), it (rain). → While Juma **was playing**, it **rained**. (was playing = background; rained = finished action)"], "takeaway": "Regular verbs add -ed. Irregular verbs change form. Did + base verb makes questions."}, {"type": "markdown", "body": "## Regular and irregular past verbs\n\n**Regular** (add -ed): play → played, visit → visited, listen → listened, watch → watched, carry → carried, stop → stopped.\n\n**Irregular** (learn by heart): go → went, see → saw, eat → ate, drink → drank, take → took, come → came, buy → bought, run → ran, sing → sang, write → wrote."}, {"type": "checkpoint", "question": "Which is the correct past form of 'eat'?", "options": ["eated", "eating", "ate", "eats"], "correct_index": 2, "explanation": "Eat is irregular. Its past form is ate."}, {"type": "markdown", "body": "## Past continuous: was/were + verb-ing\n\nUse was (I/he/she/it) or were (you/we/they) + verb-ing for an action that was happening:\n\n- I **was playing** when it rained.\n- They **were reading** at noon.\n- While Mama was cooking, Baraka ate an orange."}, {"type": "checkpoint", "question": "While I ___ reading, my friend sang. Which word completes the sentence?", "options": ["was", "is", "did", "do"], "correct_index": 0, "explanation": "A background action in the past uses was + verb-ing: I was reading."}, {"type": "callout", "style": "note", "title": "Questions with Did", "content": "Did you visit Kibaha? After did, use the base verb: Did you eat? (not: did you ate)."}, {"type": "summary", "title": "Lesson summary", "content": "Simple past = finished past actions: played, visited, watched. Irregular past forms must be learnt: went, saw, ate, drank, took. Past continuous = was/were + verb-ing for actions in progress. Questions use Did + base verb: Did you eat?"}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 45,
  $$["Talk about finished events using the simple past tense (walked, played, visited)", "Use common irregular past forms: went, saw, ate, drank, took, came", "Describe an action that was happening using the past continuous (was playing, were reading)", "Ask and answer questions about past events"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Use regular and irregular simple past forms to talk about finished events", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative verb-form questions"}, {"id": "lo-2", "outcome": "Describe background actions with was/were + verb-ing", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Ask and answer questions about past events with Did", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer past-event writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Verb card matching game", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Match base verbs with their past forms", "required_materials": "Verb cards: go/went, play/played, see/saw, eat/ate, visit/visited, drink/drank", "instructions": "Spread the cards face down. Partner A turns two cards. If they match (go — went), Partner A reads a sentence with the past verb. Continue until all cards are matched.", "expected_response": "Matched verb pairs with spoken sentences", "assessment_criteria": "Correct past forms spoken in sentences"}, {"id": "act-2", "title": "Yesterday interview", "activity_type": "pair", "estimated_minutes": 12, "learning_objective": "Ask and answer about past events", "required_materials": "No materials needed", "instructions": "Partner A asks: What did you do yesterday? Partner B answers truthfully. Include one was/were + -ing sentence. Swap roles.", "expected_response": "Short spoken past narrative", "assessment_criteria": "Past verbs and Did questions used correctly"}, {"id": "act-3", "title": "While-sentences completion", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Combine past continuous background with simple past events", "required_materials": "Exercise book", "instructions": "Complete three sentences: While I was reading, ... / They were playing when ... / Mama was cooking while ...", "expected_response": "Three while-sentences", "assessment_criteria": "Was/were + -ing and simple past used correctly"}, {"id": "act-4", "title": "My weekend paragraph (extension)", "activity_type": "individual", "estimated_minutes": 13, "learning_objective": "Write about past events in a paragraph", "required_materials": "Exercise book", "instructions": "Write a paragraph about last weekend. Use at least five past verbs, one irregular verb and one while-sentence.", "expected_response": "Short written paragraph", "assessment_criteria": "Varied past verbs used accurately"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- LESSON 5 — Words That Sound Alike (3.1)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000005',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),
  'Words That Sound Alike',
  'DEMO — Standard IV English. Learners pronounce and use words with similar sounds — see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak — correctly in speech and writing.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Words That Sound Alike

## Introduction
Listen to these two sentences. They sound the same, but they mean different things:

1. "I can **see** the mountain."
2. "We went to the **sea** at Bagamoyo."

**See** means look with the eyes. **Sea** means the big water. Words that sound alike but have different spellings and meanings are called **homophones**. In this lesson you will learn common homophones, say them clearly, and use them correctly when you speak and write.

## Learning objectives
By the end of this lesson, you will be able to:
- Pronounce words with similar sounds clearly: see/sea, by/bye/buy, right/write
- Tell the difference between homophones by their meanings
- Use homophones correctly in spoken sentences
- Choose the correct homophone when writing

## Prerequisite knowledge
You can read and write simple words and short sentences. You know common words such as see, buy, write and sun.

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
A **homophone** sounds the same as another word, but it has a different spelling and a different meaning.

Learn these pairs and groups:
- **see** (look) / **sea** (big water): "See the boat on the sea."
- **by** (near, or doer) / **bye** (goodbye) / **buy** (get by paying): "Stand by the shop. Say bye. Buy mangoes."
- **right** (correct, or right hand side) / **write** (put words on paper): "Write the right answer."
- **sun** (the hot ball in the sky) / **son** (a male child): "My son likes the sun."
- **hear** (listen with ears) / **here** (this place): "Hear the bell? Come here."
- **week** (seven days) / **weak** (not strong): "This week I feel weak."
- **their** (belonging to them) / **there** (that place): "Their home is there."

Tip: When you hear a homophone, think about the meaning. The sentence tells you which word to write.

## Worked example
Teacher says: "Please **write** your name on the right side."
1. **Write** means put words on paper — w-r-i-t-e.
2. **Right** here means the correct side of the paper — r-i-g-h-t.
3. They sound alike, but the meaning of the sentence shows which word is correct.

Now you try: "I can ___ the sea from the hill." Use your eyes → **see**. "Ships sail on the ___." Big water → **sea**.

## Guided practice
Work with a partner. Your teacher says a sentence with a homophone. Repeat it, then say which word it is and what it means.
1. "Come here and hear the story."
2. "Buy bananas by the market. Bye!"
3. "My son plays in the sun."
4. "Write the right answer this week."

## Independent practice
1. Write one sentence for each word: see, sea. Then one for each: sun, son.
2. Complete: "Stand ___ the door and say ___." (by / bye)
3. Choose the correct word: "I can hear/here the birds. Their/There nest is in the tree."

## Lesson summary
- Homophones sound alike but have different spellings and meanings.
- Common pairs: see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak, their/there.
- Use the meaning of the sentence to choose the correct word.

## Real-life application
When you write a message to a friend in Luguru or read a sign at the bus stand in Tanga, homophones matter. "I will buy food there" is not the same as "I will by food there." Correct homophones make your meaning clear.

## Suggested visual resources
- Picture cards: eyes looking (see), ocean waves (sea), sunshine (sun), a boy with his mother (son).
- A homophone word wall with drawings beside each word and its pair.
- A listen-and-point game chart with picture choices for each spoken word.

## Optional extension activity
Make a homophone picture dictionary with a partner. Draw six homophone pairs, label each picture, and write one sentence for every word. Display your pages in the classroom.
$body$,
  40,
  'en',
  'standard',
  'core_instruction',
  false,
  5,
  $$["Pronounce words with similar sounds clearly: see/sea, by/bye/buy, right/write", "Tell the difference between homophones by their meanings", "Use homophones correctly in spoken sentences", "Choose the correct homophone when writing"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Pronounce homophone pairs clearly and distinguish them by meaning", "cognitive_level": "knowledge", "assessable": true, "assessment_evidence": "Formative listening/matching questions"}, {"id": "lo-2", "outcome": "Use homophones correctly in spoken sentences", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Guided partner speaking activity"}, {"id": "lo-3", "outcome": "Choose and write the correct homophone in sentences", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer sentence writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nListen:\n\n- \"I can **see** the mountain.\" (look with the eyes)\n- \"We went to the **sea** at Bagamoyo.\" (the big water)\n\nThey sound the same, but they mean different things. Words that sound alike but have different spellings and meanings are called **homophones**."}, {"type": "definition", "term": "homophone", "pronunciation": "/HO-mo-fon/", "definition": "A word that sounds the same as another word, but has a different spelling and a different meaning.", "example": "See and sea are homophones. Right and write are homophones."}, {"type": "example", "title": "Worked example: write and right", "problem": "Teacher: \"Please write your name on the right side.\" Which word means put words on paper?", "steps": ["**Write** (w-r-i-t-e) means put words on paper.", "**Right** (r-i-g-h-t) here means the correct side.", "They sound alike, so use the meaning of the sentence to choose."], "takeaway": "Two words can sound the same. Pick the one whose meaning fits the sentence."}, {"type": "markdown", "body": "## Common homophones\n\n- **see** (look) / **sea** (big water): \"See the boat on the sea.\"\n- **by** (near) / **bye** (goodbye) / **buy** (get by paying): \"Stand by the shop. Say bye. Buy mangoes.\"\n- **right** (correct) / **write** (put words on paper): \"Write the right answer.\"\n- **sun** (ball in the sky) / **son** (male child): \"My son likes the sun.\"\n- **hear** (with ears) / **here** (this place): \"Hear the bell? Come here.\"\n- **week** (seven days) / **weak** (not strong): \"This week I feel weak.\""}, {"type": "checkpoint", "question": "I can ___ the sea from the hill. Which word fits?", "options": ["sea", "see", "son", "sun"], "correct_index": 1, "explanation": "Using your eyes is see. The sea is the big water."}, {"type": "markdown", "body": "## Say it, then write it\n\nSay the sentence aloud first. Ask: \"What does the word mean here — looking, buying, writing, or staying near?\" Then write the word with that meaning."}, {"type": "checkpoint", "question": "My ___ plays in the ___. Which pair is correct?", "options": ["sun / son", "son / sun", "see / sea", "week / weak"], "correct_index": 1, "explanation": "A male child is a son. The ball in the sky is the sun."}, {"type": "callout", "style": "tip", "title": "Meaning first", "content": "When a homophone pair sounds the same, think about the meaning in the sentence. Meaning tells you which spelling is correct."}, {"type": "summary", "title": "Lesson summary", "content": "Homophones sound alike but have different spellings and meanings. Common pairs: see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak, their/there. Use the meaning of the sentence to choose the correct word."}]$$::jsonb,
  $$[{"id": "act-1", "title": "Listen and point", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Distinguish homophones by sound and meaning", "required_materials": "Picture cards for see/sea, sun/son, hear/here", "instructions": "Partner A says one word (see). Partner B points to the correct picture and repeats the word. Swap roles.", "expected_response": "Correct picture choices for spoken homophones", "assessment_criteria": "Learner points to the correct meaning"}, {"id": "act-2", "title": "Say the sentence game", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use homophones correctly in speech", "required_materials": "Sentence strips with blanks", "instructions": "Read a sentence strip aloud. Your partner guesses the missing homophone from the meaning. Then both say the completed sentence.", "expected_response": "Spoken sentences with correct homophones", "assessment_criteria": "Correct homophones chosen from meaning"}, {"id": "act-3", "title": "Homophone sentence writing", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Write sentences using homophones correctly", "required_materials": "Exercise book", "instructions": "Write one sentence for each word in two pairs: see/sea and sun/son. Underline the homophones.", "expected_response": "Four written sentences", "assessment_criteria": "Correct spelling for each meaning"}, {"id": "act-4", "title": "Homophone picture dictionary (extension)", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Create labelled homophone pairs with drawings", "required_materials": "Paper, pencils and colours", "instructions": "Draw six homophone pairs, label each picture and write one sentence for every word.", "expected_response": "Picture dictionary pages", "assessment_criteria": "Drawings and sentences match the correct meanings"}]$$::jsonb,
  'Formative listening/matching questions (lo-1, lo-2); end-of-lesson short answers assessed for correct homophone choice by meaning (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000005', 1, 'Words That Sound Alike', 'DEMO — Standard IV English. Learners pronounce and use words with similar sounds — see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak — correctly in speech and writing.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Words That Sound Alike

## Introduction
Listen to these two sentences. They sound the same, but they mean different things:

1. "I can **see** the mountain."
2. "We went to the **sea** at Bagamoyo."

**See** means look with the eyes. **Sea** means the big water. Words that sound alike but have different spellings and meanings are called **homophones**. In this lesson you will learn common homophones, say them clearly, and use them correctly when you speak and write.

## Learning objectives
By the end of this lesson, you will be able to:
- Pronounce words with similar sounds clearly: see/sea, by/bye/buy, right/write
- Tell the difference between homophones by their meanings
- Use homophones correctly in spoken sentences
- Choose the correct homophone when writing

## Prerequisite knowledge
You can read and write simple words and short sentences. You know common words such as see, buy, write and sun.

## Estimated learning time
About 40 minutes, including the practice activities.

## Teaching explanation
A **homophone** sounds the same as another word, but it has a different spelling and a different meaning.

Learn these pairs and groups:
- **see** (look) / **sea** (big water): "See the boat on the sea."
- **by** (near, or doer) / **bye** (goodbye) / **buy** (get by paying): "Stand by the shop. Say bye. Buy mangoes."
- **right** (correct, or right hand side) / **write** (put words on paper): "Write the right answer."
- **sun** (the hot ball in the sky) / **son** (a male child): "My son likes the sun."
- **hear** (listen with ears) / **here** (this place): "Hear the bell? Come here."
- **week** (seven days) / **weak** (not strong): "This week I feel weak."
- **their** (belonging to them) / **there** (that place): "Their home is there."

Tip: When you hear a homophone, think about the meaning. The sentence tells you which word to write.

## Worked example
Teacher says: "Please **write** your name on the right side."
1. **Write** means put words on paper — w-r-i-t-e.
2. **Right** here means the correct side of the paper — r-i-g-h-t.
3. They sound alike, but the meaning of the sentence shows which word is correct.

Now you try: "I can ___ the sea from the hill." Use your eyes → **see**. "Ships sail on the ___." Big water → **sea**.

## Guided practice
Work with a partner. Your teacher says a sentence with a homophone. Repeat it, then say which word it is and what it means.
1. "Come here and hear the story."
2. "Buy bananas by the market. Bye!"
3. "My son plays in the sun."
4. "Write the right answer this week."

## Independent practice
1. Write one sentence for each word: see, sea. Then one for each: sun, son.
2. Complete: "Stand ___ the door and say ___." (by / bye)
3. Choose the correct word: "I can hear/here the birds. Their/There nest is in the tree."

## Lesson summary
- Homophones sound alike but have different spellings and meanings.
- Common pairs: see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak, their/there.
- Use the meaning of the sentence to choose the correct word.

## Real-life application
When you write a message to a friend in Luguru or read a sign at the bus stand in Tanga, homophones matter. "I will buy food there" is not the same as "I will by food there." Correct homophones make your meaning clear.

## Suggested visual resources
- Picture cards: eyes looking (see), ocean waves (sea), sunshine (sun), a boy with his mother (son).
- A homophone word wall with drawings beside each word and its pair.
- A listen-and-point game chart with picture choices for each spoken word.

## Optional extension activity
Make a homophone picture dictionary with a partner. Draw six homophone pairs, label each picture, and write one sentence for every word. Display your pages in the classroom.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nListen:\n\n- \"I can **see** the mountain.\" (look with the eyes)\n- \"We went to the **sea** at Bagamoyo.\" (the big water)\n\nThey sound the same, but they mean different things. Words that sound alike but have different spellings and meanings are called **homophones**."}, {"type": "definition", "term": "homophone", "pronunciation": "/HO-mo-fon/", "definition": "A word that sounds the same as another word, but has a different spelling and a different meaning.", "example": "See and sea are homophones. Right and write are homophones."}, {"type": "example", "title": "Worked example: write and right", "problem": "Teacher: \"Please write your name on the right side.\" Which word means put words on paper?", "steps": ["**Write** (w-r-i-t-e) means put words on paper.", "**Right** (r-i-g-h-t) here means the correct side.", "They sound alike, so use the meaning of the sentence to choose."], "takeaway": "Two words can sound the same. Pick the one whose meaning fits the sentence."}, {"type": "markdown", "body": "## Common homophones\n\n- **see** (look) / **sea** (big water): \"See the boat on the sea.\"\n- **by** (near) / **bye** (goodbye) / **buy** (get by paying): \"Stand by the shop. Say bye. Buy mangoes.\"\n- **right** (correct) / **write** (put words on paper): \"Write the right answer.\"\n- **sun** (ball in the sky) / **son** (male child): \"My son likes the sun.\"\n- **hear** (with ears) / **here** (this place): \"Hear the bell? Come here.\"\n- **week** (seven days) / **weak** (not strong): \"This week I feel weak.\""}, {"type": "checkpoint", "question": "I can ___ the sea from the hill. Which word fits?", "options": ["sea", "see", "son", "sun"], "correct_index": 1, "explanation": "Using your eyes is see. The sea is the big water."}, {"type": "markdown", "body": "## Say it, then write it\n\nSay the sentence aloud first. Ask: \"What does the word mean here — looking, buying, writing, or staying near?\" Then write the word with that meaning."}, {"type": "checkpoint", "question": "My ___ plays in the ___. Which pair is correct?", "options": ["sun / son", "son / sun", "see / sea", "week / weak"], "correct_index": 1, "explanation": "A male child is a son. The ball in the sky is the sun."}, {"type": "callout", "style": "tip", "title": "Meaning first", "content": "When a homophone pair sounds the same, think about the meaning in the sentence. Meaning tells you which spelling is correct."}, {"type": "summary", "title": "Lesson summary", "content": "Homophones sound alike but have different spellings and meanings. Common pairs: see/sea, by/bye/buy, right/write, sun/son, hear/here, week/weak, their/there. Use the meaning of the sentence to choose the correct word."}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 40,
  $$["Pronounce words with similar sounds clearly: see/sea, by/bye/buy, right/write", "Tell the difference between homophones by their meanings", "Use homophones correctly in spoken sentences", "Choose the correct homophone when writing"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Pronounce homophone pairs clearly and distinguish them by meaning", "cognitive_level": "knowledge", "assessable": true, "assessment_evidence": "Formative listening/matching questions"}, {"id": "lo-2", "outcome": "Use homophones correctly in spoken sentences", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Guided partner speaking activity"}, {"id": "lo-3", "outcome": "Choose and write the correct homophone in sentences", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer sentence writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Listen and point", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Distinguish homophones by sound and meaning", "required_materials": "Picture cards for see/sea, sun/son, hear/here", "instructions": "Partner A says one word (see). Partner B points to the correct picture and repeats the word. Swap roles.", "expected_response": "Correct picture choices for spoken homophones", "assessment_criteria": "Learner points to the correct meaning"}, {"id": "act-2", "title": "Say the sentence game", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Use homophones correctly in speech", "required_materials": "Sentence strips with blanks", "instructions": "Read a sentence strip aloud. Your partner guesses the missing homophone from the meaning. Then both say the completed sentence.", "expected_response": "Spoken sentences with correct homophones", "assessment_criteria": "Correct homophones chosen from meaning"}, {"id": "act-3", "title": "Homophone sentence writing", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Write sentences using homophones correctly", "required_materials": "Exercise book", "instructions": "Write one sentence for each word in two pairs: see/sea and sun/son. Underline the homophones.", "expected_response": "Four written sentences", "assessment_criteria": "Correct spelling for each meaning"}, {"id": "act-4", "title": "Homophone picture dictionary (extension)", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Create labelled homophone pairs with drawings", "required_materials": "Paper, pencils and colours", "instructions": "Draw six homophone pairs, label each picture and write one sentence for every word.", "expected_response": "Picture dictionary pages", "assessment_criteria": "Drawings and sentences match the correct meanings"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- LESSON 6 — Creative Writing: My School Day (3.3)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd0000000-0000-0000-0000-000000000006',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),
  'Creative Writing: My School Day',
  'DEMO — Standard IV English. Learners plan and write a short guided paragraph about their school day, using and, but, commas, full stops and question marks correctly.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Creative Writing: My School Day

## Introduction
Have you ever wished your friend could see your school day? Writing lets you show it! In this lesson you will plan and write a short paragraph about your school day — waking up, going to school, learning, playing, and going home. You will use joining words **and** and **but**, and punctuation marks — **commas, full stops,** and **question marks** — to make your writing clear and interesting.

## Learning objectives
By the end of this lesson, you will be able to:
- Plan a short paragraph about a school day using a picture stimulus
- Write simple sentences joined with and and but
- Use commas, full stops and question marks correctly
- Read a written paragraph aloud with expression

## Prerequisite knowledge
You can write short sentences about your day and you know capital letters at the start of sentences. You have learnt the past tense in Lesson 4.

## Estimated learning time
About 50 minutes, including the practice activities.

## Teaching explanation
**Planning** comes first. Look at a picture or think of your day. Ask:
1. What happened first?
2. What happened next?
3. What was the best part?
4. How did you feel?

**Joining words** make sentences flow:
- **and** joins two similar ideas: "I washed my face **and** brushed my teeth."
- **but** joins an idea that is different or surprising: "I wanted to play, **but** it rained."

**Punctuation** guides the reader:
- A **full stop** ends a sentence: "School starts at seven."
- A **comma** marks a short pause in a list: "I bought mangoes, bananas, and oranges." (In Standard IV, write the comma before and in a list is also accepted by many teachers; be consistent.)
- A **question mark** ends a question: "Did you enjoy the lesson?"
- **Capital letters** start sentences and name people and places: Amina, Dodoma.

Capital letter + full stop = a complete sentence. Commas help the reader breathe in the right places.

## Worked example
Look at the picture stimulus: a girl waking up, walking to school with friends, playing football, and reading under a tree.

Plan (notes): wakes at 6 → walks with friends → lessons → football at break → reads story → home happy.

Paragraph draft:
"My name is Zawadi, and I am in Standard Four. I wake up at six in the morning, but today I woke up late. My friends and I walked to school together. We learned English, maths, and science. At break time, we played football, but my team lost. After school, I read a story under the big mango tree. Did you enjoy your school day too?"

Notice: and joins similar ideas; but shows a difference (woke up late / team lost); commas separate list items; full stops end sentences; the question mark ends the question.

## Guided practice
Write with your partner. First look at the picture stimulus and make notes: first, next, best part, feeling. Then write a paragraph together. Check: capital letters? full stops? one and and one but? one comma list? a question at the end?

## Independent practice
1. Write a paragraph about your school day. Use and twice and but once.
2. Write one sentence with a list of three things, using commas.
3. End your paragraph with a question using a question mark.

## Lesson summary
- Plan first: first, next, best part, feeling.
- And joins similar ideas; but shows a difference.
- Full stops end sentences; commas separate list items; question marks end questions.
- Capital letters start sentences and name people and places.

## Real-life application
Write a short message to your cousin about your school day: what you learnt, who you played with, and how you felt. Good punctuation helps your cousin hear your voice in the words.

## Suggested visual resources
- A four-picture sequence stimulus: waking up, walking to school, playing at break, reading under a tree.
- A punctuation chart: full stop, comma, question mark, capital letter with example sentences.
- A word bank on the board: wake up, walk, learn, play, read, but, and, first, then, finally.

## Optional extension activity
Write your paragraph as a letter to a friend. Add one quotation of something your friend said, and read your letter aloud to the class with expression.
$body$,
  50,
  'en',
  'standard',
  'core_instruction',
  false,
  6,
  $$["Plan a short paragraph about a school day using a picture stimulus", "Write simple sentences joined with and and but", "Use commas, full stops and question marks correctly", "Read a written paragraph aloud with expression"]$$::jsonb,
  $$[{"id": "lo-1", "outcome": "Plan a short paragraph from a picture stimulus", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative planning questions"}, {"id": "lo-2", "outcome": "Join ideas with and and but correctly", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Use commas, full stops and question marks and read work aloud", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer paragraph writing"}]$$::jsonb,
  $$[{"type": "markdown", "body": "## Introduction\n\nHave you ever wished your friend could see your school day? Writing lets you show it! In this lesson you will plan and write a short paragraph about your school day, using **and, but**, commas, full stops and question marks."}, {"type": "definition", "term": "paragraph", "pronunciation": "/PA-ra-graf/", "definition": "A small group of sentences about one main idea, written together.", "example": "A paragraph about my school day tells about waking up, school, play and going home."}, {"type": "example", "title": "Worked example: planning and writing", "problem": "Look at the picture stimulus: a girl waking up, walking to school, playing football and reading under a tree. Turn the pictures into a paragraph.", "steps": ["Plan notes: wakes at 6 → walks with friends → lessons → football → reads a story → home happy.", "Draft: \"My name is Zawadi, and I am in Standard Four. I wake up at six, but today I woke up late.\"", "Continue: \"My friends and I walked to school. We learned English, maths, and science. We played football, but my team lost.\""], "takeaway": "And joins similar ideas. But shows a difference. Commas separate list items. Full stops end sentences."}, {"type": "markdown", "body": "## Joining words: and and but\n\n- **And** joins two similar ideas: \"I washed my face **and** brushed my teeth.\"\n- **But** joins a different or surprising idea: \"I wanted to play, **but** it rained.\"\n\n## Punctuation\n\n- Full stop ends a sentence: \"School starts at seven.\"\n- Comma separates list items: \"I bought mangoes, bananas, and oranges.\"\n- Question mark ends a question: \"Did you enjoy the lesson?\"\n- Capital letters start sentences: \"Amina lives in Dodoma.\""}, {"type": "checkpoint", "question": "Which sentence is punctuated correctly?", "options": ["i bought mangoes bananas and oranges", "I bought mangoes, bananas and oranges.", "I bought mangoes bananas, and oranges.", "I bought mangoes, bananas, and oranges?"], "correct_index": 1, "explanation": "Capital letter, commas in the list and a full stop at the end make the sentence correct."}, {"type": "callout", "style": "note", "title": "But shows a surprise", "content": "Use but when the second idea is different from what we expect: I was happy, but my team lost. Use and when ideas go together smoothly."}, {"type": "checkpoint", "question": "I wanted to play football, ___ it rained. Which joining word fits?", "options": ["and", "but", "because", "so"], "correct_index": 1, "explanation": "Rain stops play — a different idea — so but is correct. And joins similar ideas."}, {"type": "summary", "title": "Lesson summary", "content": "Plan first: first, next, best part, feeling. And joins similar ideas; but shows a difference. Full stops end sentences; commas separate list items; question marks end questions. Capital letters start sentences and name people and places."}]$$::jsonb,
  $$[{"id": "act-1", "title": "Picture sequence planning", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Plan a paragraph from picture stimuli", "required_materials": "Four-picture sequence: waking up, going to school, break-time play, reading", "instructions": "Look at the pictures. Write plan notes: first, next, best part, feeling.", "expected_response": "Written plan notes in order", "assessment_criteria": "Notes follow the picture sequence"}, {"id": "act-2", "title": "Join and contrast sentences", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Join sentences with and and but", "required_materials": "Sentence-pair cards", "instructions": "Partner A reads two short sentences. Partner B joins them with and or but and reads the new sentence aloud.", "expected_response": "Joined sentences spoken correctly", "assessment_criteria": "And for similar ideas, but for differences"}, {"id": "act-3", "title": "Write my school day paragraph", "activity_type": "individual", "estimated_minutes": 18, "learning_objective": "Write a guided paragraph with correct punctuation", "required_materials": "Exercise book and word bank", "instructions": "Write a paragraph about your school day. Use and twice, but once, a comma list, full stops and a final question.", "expected_response": "Written paragraph of five or more sentences", "assessment_criteria": "Punctuation and joining words used correctly"}, {"id": "act-4", "title": "Read aloud and publish (extension)", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Read creative writing aloud with expression", "required_materials": "Your written paragraph", "instructions": "Read your paragraph to the class. Listeners say which sentence they liked best and why.", "expected_response": "Oral reading of the paragraph", "assessment_criteria": "Clear reading with expression"}]$$::jsonb,
  'Formative planning/joining questions (lo-1, lo-2); end-of-lesson paragraph writing assessed for and/but use and correct commas, full stops and question marks (lo-3).',
  'draft',
  false,
  1
)
on conflict (id) do nothing;
insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd0000000-0000-0000-0000-000000000006', 1, 'Creative Writing: My School Day', 'DEMO — Standard IV English. Learners plan and write a short guided paragraph about their school day, using and, but, commas, full stops and question marks correctly.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Creative Writing: My School Day

## Introduction
Have you ever wished your friend could see your school day? Writing lets you show it! In this lesson you will plan and write a short paragraph about your school day — waking up, going to school, learning, playing, and going home. You will use joining words **and** and **but**, and punctuation marks — **commas, full stops,** and **question marks** — to make your writing clear and interesting.

## Learning objectives
By the end of this lesson, you will be able to:
- Plan a short paragraph about a school day using a picture stimulus
- Write simple sentences joined with and and but
- Use commas, full stops and question marks correctly
- Read a written paragraph aloud with expression

## Prerequisite knowledge
You can write short sentences about your day and you know capital letters at the start of sentences. You have learnt the past tense in Lesson 4.

## Estimated learning time
About 50 minutes, including the practice activities.

## Teaching explanation
**Planning** comes first. Look at a picture or think of your day. Ask:
1. What happened first?
2. What happened next?
3. What was the best part?
4. How did you feel?

**Joining words** make sentences flow:
- **and** joins two similar ideas: "I washed my face **and** brushed my teeth."
- **but** joins an idea that is different or surprising: "I wanted to play, **but** it rained."

**Punctuation** guides the reader:
- A **full stop** ends a sentence: "School starts at seven."
- A **comma** marks a short pause in a list: "I bought mangoes, bananas, and oranges." (In Standard IV, write the comma before and in a list is also accepted by many teachers; be consistent.)
- A **question mark** ends a question: "Did you enjoy the lesson?"
- **Capital letters** start sentences and name people and places: Amina, Dodoma.

Capital letter + full stop = a complete sentence. Commas help the reader breathe in the right places.

## Worked example
Look at the picture stimulus: a girl waking up, walking to school with friends, playing football, and reading under a tree.

Plan (notes): wakes at 6 → walks with friends → lessons → football at break → reads story → home happy.

Paragraph draft:
"My name is Zawadi, and I am in Standard Four. I wake up at six in the morning, but today I woke up late. My friends and I walked to school together. We learned English, maths, and science. At break time, we played football, but my team lost. After school, I read a story under the big mango tree. Did you enjoy your school day too?"

Notice: and joins similar ideas; but shows a difference (woke up late / team lost); commas separate list items; full stops end sentences; the question mark ends the question.

## Guided practice
Write with your partner. First look at the picture stimulus and make notes: first, next, best part, feeling. Then write a paragraph together. Check: capital letters? full stops? one and and one but? one comma list? a question at the end?

## Independent practice
1. Write a paragraph about your school day. Use and twice and but once.
2. Write one sentence with a list of three things, using commas.
3. End your paragraph with a question using a question mark.

## Lesson summary
- Plan first: first, next, best part, feeling.
- And joins similar ideas; but shows a difference.
- Full stops end sentences; commas separate list items; question marks end questions.
- Capital letters start sentences and name people and places.

## Real-life application
Write a short message to your cousin about your school day: what you learnt, who you played with, and how you felt. Good punctuation helps your cousin hear your voice in the words.

## Suggested visual resources
- A four-picture sequence stimulus: waking up, walking to school, playing at break, reading under a tree.
- A punctuation chart: full stop, comma, question mark, capital letter with example sentences.
- A word bank on the board: wake up, walk, learn, play, read, but, and, first, then, finally.

## Optional extension activity
Write your paragraph as a letter to a friend. Add one quotation of something your friend said, and read your letter aloud to the class with expression.
$body$,
  $$[{"type": "markdown", "body": "## Introduction\n\nHave you ever wished your friend could see your school day? Writing lets you show it! In this lesson you will plan and write a short paragraph about your school day, using **and, but**, commas, full stops and question marks."}, {"type": "definition", "term": "paragraph", "pronunciation": "/PA-ra-graf/", "definition": "A small group of sentences about one main idea, written together.", "example": "A paragraph about my school day tells about waking up, school, play and going home."}, {"type": "example", "title": "Worked example: planning and writing", "problem": "Look at the picture stimulus: a girl waking up, walking to school, playing football and reading under a tree. Turn the pictures into a paragraph.", "steps": ["Plan notes: wakes at 6 → walks with friends → lessons → football → reads a story → home happy.", "Draft: \"My name is Zawadi, and I am in Standard Four. I wake up at six, but today I woke up late.\"", "Continue: \"My friends and I walked to school. We learned English, maths, and science. We played football, but my team lost.\""], "takeaway": "And joins similar ideas. But shows a difference. Commas separate list items. Full stops end sentences."}, {"type": "markdown", "body": "## Joining words: and and but\n\n- **And** joins two similar ideas: \"I washed my face **and** brushed my teeth.\"\n- **But** joins a different or surprising idea: \"I wanted to play, **but** it rained.\"\n\n## Punctuation\n\n- Full stop ends a sentence: \"School starts at seven.\"\n- Comma separates list items: \"I bought mangoes, bananas, and oranges.\"\n- Question mark ends a question: \"Did you enjoy the lesson?\"\n- Capital letters start sentences: \"Amina lives in Dodoma.\""}, {"type": "checkpoint", "question": "Which sentence is punctuated correctly?", "options": ["i bought mangoes bananas and oranges", "I bought mangoes, bananas and oranges.", "I bought mangoes bananas, and oranges.", "I bought mangoes, bananas, and oranges?"], "correct_index": 1, "explanation": "Capital letter, commas in the list and a full stop at the end make the sentence correct."}, {"type": "callout", "style": "note", "title": "But shows a surprise", "content": "Use but when the second idea is different from what we expect: I was happy, but my team lost. Use and when ideas go together smoothly."}, {"type": "checkpoint", "question": "I wanted to play football, ___ it rained. Which joining word fits?", "options": ["and", "but", "because", "so"], "correct_index": 1, "explanation": "Rain stops play — a different idea — so but is correct. And joins similar ideas."}, {"type": "summary", "title": "Lesson summary", "content": "Plan first: first, next, best part, feeling. And joins similar ideas; but shows a difference. Full stops end sentences; commas separate list items; question marks end questions. Capital letters start sentences and name people and places."}]$$::jsonb, 'draft', 'standard', 'core_instruction', 'en', 50,
  $$["Plan a short paragraph about a school day using a picture stimulus", "Write simple sentences joined with and and but", "Use commas, full stops and question marks correctly", "Read a written paragraph aloud with expression"]$$::jsonb, $$[{"id": "lo-1", "outcome": "Plan a short paragraph from a picture stimulus", "cognitive_level": "comprehension", "assessable": true, "assessment_evidence": "Formative planning questions"}, {"id": "lo-2", "outcome": "Join ideas with and and but correctly", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Guided sentence completion"}, {"id": "lo-3", "outcome": "Use commas, full stops and question marks and read work aloud", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Short-answer paragraph writing"}]$$::jsonb, $$[{"id": "act-1", "title": "Picture sequence planning", "activity_type": "individual", "estimated_minutes": 10, "learning_objective": "Plan a paragraph from picture stimuli", "required_materials": "Four-picture sequence: waking up, going to school, break-time play, reading", "instructions": "Look at the pictures. Write plan notes: first, next, best part, feeling.", "expected_response": "Written plan notes in order", "assessment_criteria": "Notes follow the picture sequence"}, {"id": "act-2", "title": "Join and contrast sentences", "activity_type": "pair", "estimated_minutes": 10, "learning_objective": "Join sentences with and and but", "required_materials": "Sentence-pair cards", "instructions": "Partner A reads two short sentences. Partner B joins them with and or but and reads the new sentence aloud.", "expected_response": "Joined sentences spoken correctly", "assessment_criteria": "And for similar ideas, but for differences"}, {"id": "act-3", "title": "Write my school day paragraph", "activity_type": "individual", "estimated_minutes": 18, "learning_objective": "Write a guided paragraph with correct punctuation", "required_materials": "Exercise book and word bank", "instructions": "Write a paragraph about your school day. Use and twice, but once, a comma list, full stops and a final question.", "expected_response": "Written paragraph of five or more sentences", "assessment_criteria": "Punctuation and joining words used correctly"}, {"id": "act-4", "title": "Read aloud and publish (extension)", "activity_type": "individual", "estimated_minutes": 12, "learning_objective": "Read creative writing aloud with expression", "required_materials": "Your written paragraph", "instructions": "Read your paragraph to the class. Listeners say which sentence they liked best and why.", "expected_response": "Oral reading of the paragraph", "assessment_criteria": "Clear reading with expression"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- SHORTS (12 draft micro-lessons, 2 per full lesson)
insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000101',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),
  'Short: Objects at School',
  'DEMO — Standard IV English Short. School objects and their place.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Objects at School

## Introduction
Classroom objects belong at school. A chalkboard, desks and chairs are found in the classroom.

## Learning objectives
By the end of this lesson, you will be able to:
- Classroom objects belong at school

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Classroom objects belong at school. A chalkboard, desks and chairs are found in the classroom.

## Worked example
Name it: This is a chalkboard. Say the place: A chalkboard is at school. Use it: The teacher writes on the chalkboard.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Name the object, say its place: school objects live in the classroom.

## Real-life application
Use this one concept today: Name the object, say its place: school objects live in the classroom.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Vocabulary Around Us".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  11,
  $$["Classroom objects belong at school"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Name the object, say its place: school objects live in the classroom.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Vocabulary Around Us\" (d0000000-0000-0000-0000-000000000001). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nClassroom objects belong at school. A chalkboard, desks and chairs are found in the classroom."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Name it: This is a chalkboard.", "Say the place: A chalkboard is at school.", "Use it: The teacher writes on the chalkboard."], "takeaway": "Name the object, say its place: school objects live in the classroom."}, {"type": "summary", "title": "Remember", "content": "Name the object, say its place: school objects live in the classroom."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000101', 1, 'Short: Objects at School', 'DEMO — Standard IV English Short. School objects and their place.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Objects at School

## Introduction
Classroom objects belong at school. A chalkboard, desks and chairs are found in the classroom.

## Learning objectives
By the end of this lesson, you will be able to:
- Classroom objects belong at school

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Classroom objects belong at school. A chalkboard, desks and chairs are found in the classroom.

## Worked example
Name it: This is a chalkboard. Say the place: A chalkboard is at school. Use it: The teacher writes on the chalkboard.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Name the object, say its place: school objects live in the classroom.

## Real-life application
Use this one concept today: Name the object, say its place: school objects live in the classroom.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Vocabulary Around Us".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Vocabulary Around Us\" (d0000000-0000-0000-0000-000000000001). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nClassroom objects belong at school. A chalkboard, desks and chairs are found in the classroom."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Name it: This is a chalkboard.", "Say the place: A chalkboard is at school.", "Use it: The teacher writes on the chalkboard."], "takeaway": "Name the object, say its place: school objects live in the classroom."}, {"type": "summary", "title": "Remember", "content": "Name the object, say its place: school objects live in the classroom."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Classroom objects belong at school"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Name the object, say its place: school objects live in the classroom.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000102',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),
  'Short: Describing an Object',
  'DEMO — Standard IV English Short. Describing objects.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Describing an Object

## Introduction
A describing word tells what an object is like: big, small, clean, fresh, broken.

## Learning objectives
By the end of this lesson, you will be able to:
- A describing word tells what an object is like: big, small, clean, fresh, broken

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
A describing word tells what an object is like: big, small, clean, fresh, broken.

## Worked example
Pick an object: a sufuria. Add a describing word: The big sufuria is in the kitchen.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Object + describing word + place makes a strong sentence.

## Real-life application
Use this one concept today: Object + describing word + place makes a strong sentence.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Vocabulary Around Us".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  12,
  $$["A describing word tells what an object is like: big, small, clean, fresh, broken"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Object + describing word + place makes a strong sentence.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Vocabulary Around Us\" (d0000000-0000-0000-0000-000000000001). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nA describing word tells what an object is like: big, small, clean, fresh, broken."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Pick an object: a sufuria.", "Add a describing word: The big sufuria is in the kitchen."], "takeaway": "Object + describing word + place makes a strong sentence."}, {"type": "summary", "title": "Remember", "content": "Object + describing word + place makes a strong sentence."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000102', 1, 'Short: Describing an Object', 'DEMO — Standard IV English Short. Describing objects.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Describing an Object

## Introduction
A describing word tells what an object is like: big, small, clean, fresh, broken.

## Learning objectives
By the end of this lesson, you will be able to:
- A describing word tells what an object is like: big, small, clean, fresh, broken

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
A describing word tells what an object is like: big, small, clean, fresh, broken.

## Worked example
Pick an object: a sufuria. Add a describing word: The big sufuria is in the kitchen.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Object + describing word + place makes a strong sentence.

## Real-life application
Use this one concept today: Object + describing word + place makes a strong sentence.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Vocabulary Around Us".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Vocabulary Around Us\" (d0000000-0000-0000-0000-000000000001). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nA describing word tells what an object is like: big, small, clean, fresh, broken."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Pick an object: a sufuria.", "Add a describing word: The big sufuria is in the kitchen."], "takeaway": "Object + describing word + place makes a strong sentence."}, {"type": "summary", "title": "Remember", "content": "Object + describing word + place makes a strong sentence."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["A describing word tells what an object is like: big, small, clean, fresh, broken"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Object + describing word + place makes a strong sentence.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000201',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),
  'Short: Many or Much?',
  'DEMO — Standard IV English Short. Many versus much.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Many or Much?

## Introduction
Many is for things we can count (many books). Much is for things we cannot count one by one (much water).

## Learning objectives
By the end of this lesson, you will be able to:
- Many is for things we can count (many books)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Many is for things we can count (many books). Much is for things we cannot count one by one (much water).

## Worked example
Books: count them 1, 2, 3, so many books. Water: cannot count by ones, so much water.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Countable means many. Uncountable means much.

## Real-life application
Use this one concept today: Countable means many. Uncountable means much.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Quantities".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  21,
  $$["Many is for things we can count (many books)"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Countable means many. Uncountable means much.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Quantities\" (d0000000-0000-0000-0000-000000000002). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nMany is for things we can count (many books). Much is for things we cannot count one by one (much water)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Books: count them 1, 2, 3, so many books.", "Water: cannot count by ones, so much water."], "takeaway": "Countable means many. Uncountable means much."}, {"type": "summary", "title": "Remember", "content": "Countable means many. Uncountable means much."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000201', 1, 'Short: Many or Much?', 'DEMO — Standard IV English Short. Many versus much.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Many or Much?

## Introduction
Many is for things we can count (many books). Much is for things we cannot count one by one (much water).

## Learning objectives
By the end of this lesson, you will be able to:
- Many is for things we can count (many books)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Many is for things we can count (many books). Much is for things we cannot count one by one (much water).

## Worked example
Books: count them 1, 2, 3, so many books. Water: cannot count by ones, so much water.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Countable means many. Uncountable means much.

## Real-life application
Use this one concept today: Countable means many. Uncountable means much.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Quantities".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Quantities\" (d0000000-0000-0000-0000-000000000002). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nMany is for things we can count (many books). Much is for things we cannot count one by one (much water)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Books: count them 1, 2, 3, so many books.", "Water: cannot count by ones, so much water."], "takeaway": "Countable means many. Uncountable means much."}, {"type": "summary", "title": "Remember", "content": "Countable means many. Uncountable means much."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Many is for things we can count (many books)"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Countable means many. Uncountable means much.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000202',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),
  'Short: Some and Any',
  'DEMO — Standard IV English Short. Some and any.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Some and Any

## Introduction
Some is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice).

## Learning objectives
By the end of this lesson, you will be able to:
- Some is for positive sentences and offers (some tea)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Some is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice).

## Worked example
Offer: Would you like some tea? Ask: Do you have any bread? Say no: We do not have any meat.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Positive or offer means some. Question or negative means any.

## Real-life application
Use this one concept today: Positive or offer means some. Question or negative means any.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Quantities".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  22,
  $$["Some is for positive sentences and offers (some tea)"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Positive or offer means some. Question or negative means any.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Quantities\" (d0000000-0000-0000-0000-000000000002). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSome is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Offer: Would you like some tea?", "Ask: Do you have any bread?", "Say no: We do not have any meat."], "takeaway": "Positive or offer means some. Question or negative means any."}, {"type": "summary", "title": "Remember", "content": "Positive or offer means some. Question or negative means any."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000202', 1, 'Short: Some and Any', 'DEMO — Standard IV English Short. Some and any.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Some and Any

## Introduction
Some is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice).

## Learning objectives
By the end of this lesson, you will be able to:
- Some is for positive sentences and offers (some tea)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Some is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice).

## Worked example
Offer: Would you like some tea? Ask: Do you have any bread? Say no: We do not have any meat.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Positive or offer means some. Question or negative means any.

## Real-life application
Use this one concept today: Positive or offer means some. Question or negative means any.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Quantities".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Quantities\" (d0000000-0000-0000-0000-000000000002). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSome is for positive sentences and offers (some tea). Any is for questions and negatives (any milk? not any rice)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Offer: Would you like some tea?", "Ask: Do you have any bread?", "Say no: We do not have any meat."], "takeaway": "Positive or offer means some. Question or negative means any."}, {"type": "summary", "title": "Remember", "content": "Positive or offer means some. Question or negative means any."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Some is for positive sentences and offers (some tea)"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Positive or offer means some. Question or negative means any.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000301',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),
  'Short: In, On, Under',
  'DEMO — Standard IV English Short. In, on, under.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: In, On, Under

## Introduction
In shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair).

## Learning objectives
By the end of this lesson, you will be able to:
- In shows inside (in the bag)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
In shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair).

## Worked example
Books go in the bag. The ruler is on the desk. The ball is under the desk.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Inside means in. On top means on. Below means under.

## Real-life application
Use this one concept today: Inside means in. On top means on. Below means under.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Prepositions of Place and Time".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  31,
  $$["In shows inside (in the bag)"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Inside means in. On top means on. Below means under.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Prepositions of Place and Time\" (d0000000-0000-0000-0000-000000000003). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nIn shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Books go in the bag.", "The ruler is on the desk.", "The ball is under the desk."], "takeaway": "Inside means in. On top means on. Below means under."}, {"type": "summary", "title": "Remember", "content": "Inside means in. On top means on. Below means under."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000301', 1, 'Short: In, On, Under', 'DEMO — Standard IV English Short. In, on, under.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: In, On, Under

## Introduction
In shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair).

## Learning objectives
By the end of this lesson, you will be able to:
- In shows inside (in the bag)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
In shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair).

## Worked example
Books go in the bag. The ruler is on the desk. The ball is under the desk.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Inside means in. On top means on. Below means under.

## Real-life application
Use this one concept today: Inside means in. On top means on. Below means under.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Prepositions of Place and Time".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Prepositions of Place and Time\" (d0000000-0000-0000-0000-000000000003). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nIn shows inside (in the bag). On shows on top (on the desk). Under shows below (under the chair)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Books go in the bag.", "The ruler is on the desk.", "The ball is under the desk."], "takeaway": "Inside means in. On top means on. Below means under."}, {"type": "summary", "title": "Remember", "content": "Inside means in. On top means on. Below means under."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["In shows inside (in the bag)"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Inside means in. On top means on. Below means under.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000302',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),
  'Short: Days Take On',
  'DEMO — Standard IV English Short. Time prepositions.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Days Take On

## Introduction
Days take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon).

## Learning objectives
By the end of this lesson, you will be able to:
- Days take on (on Monday)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Days take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon).

## Worked example
Sports day is on Friday. We learn in the morning. Lunch is at noon.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- on with days, in with parts of the day, at with clock times.

## Real-life application
Use this one concept today: on with days, in with parts of the day, at with clock times.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Prepositions of Place and Time".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  32,
  $$["Days take on (on Monday)"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "on with days, in with parts of the day, at with clock times.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Prepositions of Place and Time\" (d0000000-0000-0000-0000-000000000003). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nDays take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Sports day is on Friday.", "We learn in the morning.", "Lunch is at noon."], "takeaway": "on with days, in with parts of the day, at with clock times."}, {"type": "summary", "title": "Remember", "content": "on with days, in with parts of the day, at with clock times."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000302', 1, 'Short: Days Take On', 'DEMO — Standard IV English Short. Time prepositions.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Days Take On

## Introduction
Days take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon).

## Learning objectives
By the end of this lesson, you will be able to:
- Days take on (on Monday)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Days take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon).

## Worked example
Sports day is on Friday. We learn in the morning. Lunch is at noon.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- on with days, in with parts of the day, at with clock times.

## Real-life application
Use this one concept today: on with days, in with parts of the day, at with clock times.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Prepositions of Place and Time".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Prepositions of Place and Time\" (d0000000-0000-0000-0000-000000000003). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nDays take on (on Monday). Parts of the day take in (in the morning). Clock times take at (at noon)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Sports day is on Friday.", "We learn in the morning.", "Lunch is at noon."], "takeaway": "on with days, in with parts of the day, at with clock times."}, {"type": "summary", "title": "Remember", "content": "on with days, in with parts of the day, at with clock times."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Days take on (on Monday)"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "on with days, in with parts of the day, at with clock times.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000401',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),
  'Short: Regular Past Verbs',
  'DEMO — Standard IV English Short. Regular past verbs.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Regular Past Verbs

## Introduction
Regular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped.

## Learning objectives
By the end of this lesson, you will be able to:
- Regular verbs add -ed for the past: play becomes played, visit becomes visited

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Regular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped.

## Worked example
Play becomes played: We played yesterday. Visit becomes visited: Juma visited Kibaha.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Regular past means base verb plus -ed.

## Real-life application
Use this one concept today: Regular past means base verb plus -ed.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Past Events".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  41,
  $$["Regular verbs add -ed for the past: play becomes played, visit becomes visited"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Regular past means base verb plus -ed.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Past Events\" (d0000000-0000-0000-0000-000000000004). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nRegular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Play becomes played: We played yesterday.", "Visit becomes visited: Juma visited Kibaha."], "takeaway": "Regular past means base verb plus -ed."}, {"type": "summary", "title": "Remember", "content": "Regular past means base verb plus -ed."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000401', 1, 'Short: Regular Past Verbs', 'DEMO — Standard IV English Short. Regular past verbs.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Regular Past Verbs

## Introduction
Regular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped.

## Learning objectives
By the end of this lesson, you will be able to:
- Regular verbs add -ed for the past: play becomes played, visit becomes visited

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Regular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped.

## Worked example
Play becomes played: We played yesterday. Visit becomes visited: Juma visited Kibaha.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Regular past means base verb plus -ed.

## Real-life application
Use this one concept today: Regular past means base verb plus -ed.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Past Events".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Past Events\" (d0000000-0000-0000-0000-000000000004). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nRegular verbs add -ed for the past: play becomes played, visit becomes visited. Carry becomes carried; stop becomes stopped."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Play becomes played: We played yesterday.", "Visit becomes visited: Juma visited Kibaha."], "takeaway": "Regular past means base verb plus -ed."}, {"type": "summary", "title": "Remember", "content": "Regular past means base verb plus -ed."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Regular verbs add -ed for the past: play becomes played, visit becomes visited"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Regular past means base verb plus -ed.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000402',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),
  'Short: Irregular Past Verbs',
  'DEMO — Standard IV English Short. Irregular past verbs.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Irregular Past Verbs

## Introduction
Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart.

## Learning objectives
By the end of this lesson, you will be able to:
- Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart.

## Worked example
Go becomes went: I went to the market. Eat becomes ate: They ate sweet potatoes.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- go/went, eat/ate, drink/drank, see/saw. Learn by heart.

## Real-life application
Use this one concept today: go/went, eat/ate, drink/drank, see/saw. Learn by heart.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Past Events".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  42,
  $$["Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "go/went, eat/ate, drink/drank, see/saw. Learn by heart.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Past Events\" (d0000000-0000-0000-0000-000000000004). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSome verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Go becomes went: I went to the market.", "Eat becomes ate: They ate sweet potatoes."], "takeaway": "go/went, eat/ate, drink/drank, see/saw. Learn by heart."}, {"type": "summary", "title": "Remember", "content": "go/went, eat/ate, drink/drank, see/saw. Learn by heart."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000402', 1, 'Short: Irregular Past Verbs', 'DEMO — Standard IV English Short. Irregular past verbs.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Irregular Past Verbs

## Introduction
Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart.

## Learning objectives
By the end of this lesson, you will be able to:
- Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart.

## Worked example
Go becomes went: I went to the market. Eat becomes ate: They ate sweet potatoes.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- go/went, eat/ate, drink/drank, see/saw. Learn by heart.

## Real-life application
Use this one concept today: go/went, eat/ate, drink/drank, see/saw. Learn by heart.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Talking About Past Events".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Talking About Past Events\" (d0000000-0000-0000-0000-000000000004). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSome verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw. Learn them by heart."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Go becomes went: I went to the market.", "Eat becomes ate: They ate sweet potatoes."], "takeaway": "go/went, eat/ate, drink/drank, see/saw. Learn by heart."}, {"type": "summary", "title": "Remember", "content": "go/went, eat/ate, drink/drank, see/saw. Learn by heart."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Some verbs change form in the past: go becomes went, eat becomes ate, drink becomes drank, see becomes saw"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "go/went, eat/ate, drink/drank, see/saw. Learn by heart.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' and st.display_order = 3 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000501',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),
  'Short: See and Sea',
  'DEMO — Standard IV English Short. See and sea.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: See and Sea

## Introduction
See means look with the eyes. Sea means the big water. They sound the same but mean different things.

## Learning objectives
By the end of this lesson, you will be able to:
- See means look with the eyes

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
See means look with the eyes. Sea means the big water. They sound the same but mean different things.

## Worked example
I see the mountain. (eyes) Ships sail on the sea. (water)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- see means look. sea means big water.

## Real-life application
Use this one concept today: see means look. sea means big water.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Words That Sound Alike".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  51,
  $$["See means look with the eyes"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "see means look. sea means big water.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Words That Sound Alike\" (d0000000-0000-0000-0000-000000000005). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSee means look with the eyes. Sea means the big water. They sound the same but mean different things."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["I see the mountain. (eyes)", "Ships sail on the sea. (water)"], "takeaway": "see means look. sea means big water."}, {"type": "summary", "title": "Remember", "content": "see means look. sea means big water."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000501', 1, 'Short: See and Sea', 'DEMO — Standard IV English Short. See and sea.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: See and Sea

## Introduction
See means look with the eyes. Sea means the big water. They sound the same but mean different things.

## Learning objectives
By the end of this lesson, you will be able to:
- See means look with the eyes

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
See means look with the eyes. Sea means the big water. They sound the same but mean different things.

## Worked example
I see the mountain. (eyes) Ships sail on the sea. (water)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- see means look. sea means big water.

## Real-life application
Use this one concept today: see means look. sea means big water.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Words That Sound Alike".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Words That Sound Alike\" (d0000000-0000-0000-0000-000000000005). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nSee means look with the eyes. Sea means the big water. They sound the same but mean different things."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["I see the mountain. (eyes)", "Ships sail on the sea. (water)"], "takeaway": "see means look. sea means big water."}, {"type": "summary", "title": "Remember", "content": "see means look. sea means big water."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["See means look with the eyes"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "see means look. sea means big water.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000502',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),
  'Short: Write and Right',
  'DEMO — Standard IV English Short. Write and right.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Write and Right

## Introduction
Write means put words on paper. Right means correct, or the right-hand side.

## Learning objectives
By the end of this lesson, you will be able to:
- Write means put words on paper

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Write means put words on paper. Right means correct, or the right-hand side.

## Worked example
Write your name. (paper) That answer is right. (correct)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- write means put words on paper. right means correct.

## Real-life application
Use this one concept today: write means put words on paper. right means correct.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Words That Sound Alike".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  52,
  $$["Write means put words on paper"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "write means put words on paper. right means correct.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Words That Sound Alike\" (d0000000-0000-0000-0000-000000000005). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nWrite means put words on paper. Right means correct, or the right-hand side."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Write your name. (paper)", "That answer is right. (correct)"], "takeaway": "write means put words on paper. right means correct."}, {"type": "summary", "title": "Remember", "content": "write means put words on paper. right means correct."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000502', 1, 'Short: Write and Right', 'DEMO — Standard IV English Short. Write and right.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Write and Right

## Introduction
Write means put words on paper. Right means correct, or the right-hand side.

## Learning objectives
By the end of this lesson, you will be able to:
- Write means put words on paper

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
Write means put words on paper. Right means correct, or the right-hand side.

## Worked example
Write your name. (paper) That answer is right. (correct)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- write means put words on paper. right means correct.

## Real-life application
Use this one concept today: write means put words on paper. right means correct.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Words That Sound Alike".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Words That Sound Alike\" (d0000000-0000-0000-0000-000000000005). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nWrite means put words on paper. Right means correct, or the right-hand side."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["Write your name. (paper)", "That answer is right. (correct)"], "takeaway": "write means put words on paper. right means correct."}, {"type": "summary", "title": "Remember", "content": "write means put words on paper. right means correct."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["Write means put words on paper"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "write means put words on paper. right means correct.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' and st.display_order = 1 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000601',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),
  'Short: And and But',
  'DEMO — Standard IV English Short. And and but.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: And and But

## Introduction
And joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained).

## Learning objectives
By the end of this lesson, you will be able to:
- And joins similar ideas (friends and I)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
And joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained).

## Worked example
My friends and I walked to school. I wanted to play, but it rained.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- and means together. but means a different idea.

## Real-life application
Use this one concept today: and means together. but means a different idea.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Creative Writing: My School Day".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  61,
  $$["And joins similar ideas (friends and I)"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "and means together. but means a different idea.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Creative Writing: My School Day\" (d0000000-0000-0000-0000-000000000006). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nAnd joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["My friends and I walked to school.", "I wanted to play, but it rained."], "takeaway": "and means together. but means a different idea."}, {"type": "summary", "title": "Remember", "content": "and means together. but means a different idea."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000601', 1, 'Short: And and But', 'DEMO — Standard IV English Short. And and but.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: And and But

## Introduction
And joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained).

## Learning objectives
By the end of this lesson, you will be able to:
- And joins similar ideas (friends and I)

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
And joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained).

## Worked example
My friends and I walked to school. I wanted to play, but it rained.

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- and means together. but means a different idea.

## Real-life application
Use this one concept today: and means together. but means a different idea.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Creative Writing: My School Day".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Creative Writing: My School Day\" (d0000000-0000-0000-0000-000000000006). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nAnd joins similar ideas (friends and I). But shows a different idea (I wanted to play, but it rained)."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["My friends and I walked to school.", "I wanted to play, but it rained."], "takeaway": "and means together. but means a different idea."}, {"type": "summary", "title": "Remember", "content": "and means together. but means a different idea."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["And joins similar ideas (friends and I)"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "and means together. but means a different idea.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;

insert into public.lessons (
  id, country_code, curriculum_id, curriculum_version_id, education_level_id, grade_id, subject_id, main_competence_id, specific_competence_id, topic_id, subtopic_id, title, summary, body_markdown, estimated_minutes, language_code, difficulty_level, lesson_type, is_free_preview, display_order, learning_objectives, learning_outcomes, content_blocks, teaching_activities, assessment_criteria, status, is_published, version_number
) values (
  'd1000000-0000-0000-0000-000000000602',
  'TZ',
  (select id from public.curricula where country_code='TZ' and code='TIE' limit 1),
  (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1),
  (select id from public.education_grades where code='STANDARD_4' limit 1),
  (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),
  (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  (select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),
  'Short: Full Stops and Commas',
  'DEMO — Standard IV English Short. Punctuation basics.',
  $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Full Stops and Commas

## Introduction
A full stop ends a sentence. A comma separates list items: English, maths, and science.

## Learning objectives
By the end of this lesson, you will be able to:
- A full stop ends a sentence

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
A full stop ends a sentence. A comma separates list items: English, maths, and science.

## Worked example
School starts at seven. (full stop) We learned English, maths, and science. (commas)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Full stop ends a sentence. Commas separate list items.

## Real-life application
Use this one concept today: Full stop ends a sentence. Commas separate list items.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Creative Writing: My School Day".
$body$,
  5,
  'en',
  'standard',
  'guided_practice',
  false,
  62,
  $$["A full stop ends a sentence"]$$::jsonb,
  $$[{"id": "lo-s1", "outcome": "Full stop ends a sentence. Commas separate list items.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Creative Writing: My School Day\" (d0000000-0000-0000-0000-000000000006). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nA full stop ends a sentence. A comma separates list items: English, maths, and science."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["School starts at seven. (full stop)", "We learned English, maths, and science. (commas)"], "takeaway": "Full stop ends a sentence. Commas separate list items."}, {"type": "summary", "title": "Remember", "content": "Full stop ends a sentence. Commas separate list items."}]$$::jsonb,
  $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  'Quick check (lo-s1) on the single concept.',
  'draft',
  false,
  1
)
on conflict (id) do nothing;

insert into public.lesson_revisions (
  lesson_id, version_number, title, summary, body_markdown, content_blocks,
  status, difficulty_level, lesson_type, language_code, estimated_minutes,
  learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot, change_summary
)
select
  'd1000000-0000-0000-0000-000000000602', 1, 'Short: Full Stops and Commas', 'DEMO — Standard IV English Short. Punctuation basics.', $body$
!!! DEMO LESSON — not published. Original LearnTZ demonstration content for Standard IV English (Tanzania, TIE 2023). !!!

# Short: Full Stops and Commas

## Introduction
A full stop ends a sentence. A comma separates list items: English, maths, and science.

## Learning objectives
By the end of this lesson, you will be able to:
- A full stop ends a sentence

## Prerequisite knowledge
Basic Standard IV English from the linked full lesson.

## Estimated learning time
About 5 minutes, including the practice activities.

## Teaching explanation
A full stop ends a sentence. A comma separates list items: English, maths, and science.

## Worked example
School starts at seven. (full stop) We learned English, maths, and science. (commas)

## Guided practice
Answer the quick-check questions below.

## Independent practice
Then open the full lesson for more practice.

## Lesson summary
- Full stop ends a sentence. Commas separate list items.

## Real-life application
Use this one concept today: Full stop ends a sentence. Commas separate list items.

## Suggested visual resources
- One clear picture or chart showing the concept.

## Optional extension activity
Continue to the full lesson "Creative Writing: My School Day".
$body$,
  $$[{"type": "callout", "style": "note", "title": "Short linked to full lesson", "content": "This Short belongs to the full lesson \"Creative Writing: My School Day\" (d0000000-0000-0000-0000-000000000006). Finish this Short, then continue in the full lesson to practise more."}, {"type": "markdown", "body": "## The one concept\n\nA full stop ends a sentence. A comma separates list items: English, maths, and science."}, {"type": "example", "title": "Worked example", "problem": "Watch the steps, then try the quick check below.", "steps": ["School starts at seven. (full stop)", "We learned English, maths, and science. (commas)"], "takeaway": "Full stop ends a sentence. Commas separate list items."}, {"type": "summary", "title": "Remember", "content": "Full stop ends a sentence. Commas separate list items."}]$$::jsonb, 'draft', 'standard', 'guided_practice', 'en', 5,
  $$["A full stop ends a sentence"]$$::jsonb, $$[{"id": "lo-s1", "outcome": "Full stop ends a sentence. Commas separate list items.", "cognitive_level": "application", "assessable": true, "assessment_evidence": "Quick check questions"}]$$::jsonb, $$[{"id": "act-s1", "title": "Quick check", "activity_type": "individual", "estimated_minutes": 3, "learning_objective": "Check the one concept", "required_materials": "This Short", "instructions": "Answer the two quick-check questions.", "expected_response": "Two correct answers", "assessment_criteria": "Correct answers with explanations"}, {"id": "act-s2", "title": "Continue to full lesson", "activity_type": "individual", "estimated_minutes": 2, "learning_objective": "Move to deeper practice", "required_materials": "Full lesson link in the first block", "instructions": "Open the full lesson and complete its practice.", "expected_response": "Full lesson opened", "assessment_criteria": "Learner proceeds to full lesson"}]$$::jsonb,
  jsonb_build_object('country_code','TZ','curriculum_id',(select id from public.curricula where country_code='TZ' and code='TIE' limit 1),'curriculum_version_id',(select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),'education_level_id',(select id from public.education_levels where code='PRIMARY' limit 1),'grade_id',(select id from public.education_grades where code='STANDARD_4' limit 1),'subject_id',(select id from public.subjects where code='tie-pri-english-standard4' limit 1),'main_competence_id',(select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1),'specific_competence_id',(select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'topic_id',(select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),'subtopic_id',(select st.id from public.subtopics st join public.topics t on t.id = st.topic_id join public.subjects s on s.id = t.subject_id join public.curriculum_specific_competences sc on sc.topic_id = t.id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' and st.display_order = 2 limit 1),'demo',true),
  'DEMO seed: initial draft created by migration 20261209000100'
on conflict (lesson_id, version_number) do nothing;
-- MEDIA ASSETS (6 pending-review placeholders)
insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000001', 'DEMO Std4 English place chart (Home School Market Hospital)', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'image', 'lesson-media/tz/std4/en-place-chart.png', 0,
  'Suggested visual: four-column place chart with one drawing per column.', 'Suggested visual: four-column place chart with one drawing per column.', 'lesson-media', 'tz/std4/en-place-chart.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;

insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000002', 'DEMO Std4 English classroom picture for position description', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'image', 'lesson-media/tz/std4/en-classroom-positions.png', 0,
  'Suggested visual: classroom with desk, chair, bag, door and window.', 'Suggested visual: classroom with desk, chair, bag, door and window.', 'lesson-media', 'tz/std4/en-classroom-positions.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;

insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000003', 'DEMO Std4 English market quantity picture', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'image', 'lesson-media/tz/std4/en-market-quantities.png', 0,
  'Suggested visual: market stall with countable oranges and uncountable rice sacks.', 'Suggested visual: market stall with countable oranges and uncountable rice sacks.', 'lesson-media', 'tz/std4/en-market-quantities.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;

insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000004', 'DEMO Std4 English Juma visit picture sequence', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'illustration', 'lesson-media/tz/std4/en-juma-visit-sequence.png', 0,
  'Suggested visual: four pictures of a grandmother visit for past-tense narration.', 'Suggested visual: four pictures of a grandmother visit for past-tense narration.', 'lesson-media', 'tz/std4/en-juma-visit-sequence.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;

insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000005', 'DEMO Std4 English homophone picture cards', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'image', 'lesson-media/tz/std4/en-homophone-cards.png', 0,
  'Suggested visual: picture cards for see/sea, sun/son, hear/here.', 'Suggested visual: picture cards for see/sea, sun/son, hear/here.', 'lesson-media', 'tz/std4/en-homophone-cards.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;

insert into public.content_media_assets (
  id, title, country_code, subject_id, media_type, file_url, file_size_bytes,
  alt_text, description, storage_bucket, storage_object_path, mime_type,
  license_type, copyright_cleared, review_status
)
select
  'd4000000-0000-0000-0000-000000000006', 'DEMO Std4 English school day picture sequence', 'TZ', (select id from public.subjects where code='tie-pri-english-standard4' limit 1), 'illustration', 'lesson-media/tz/std4/en-school-day-sequence.png', 0,
  'Suggested visual: waking up, walking to school, break play, reading under a tree.', 'Suggested visual: waking up, walking to school, break play, reading under a tree.', 'lesson-media', 'tz/std4/en-school-day-sequence.png', 'image/png',
  'unverified', false, 'pending_review'
on conflict (id) do nothing;
-- QUESTIONS (84 draft rows)
insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000101', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'matching', 'easy', 'Match each object with the place where it belongs.',
  $${"premises": [{"id": "p1", "text": "sufuria"}, {"id": "p2", "text": "chalkboard"}, {"id": "p3", "text": "mangoes"}, {"id": "p4", "text": "syringe"}], "responses": [{"id": "r1", "text": "At home, in the kitchen"}, {"id": "r2", "text": "At school"}, {"id": "r3", "text": "At the market"}, {"id": "r4", "text": "At the hospital"}]}$$::jsonb, $${"p1": "r1", "p2": "r2", "p3": "r3", "p4": "r4"}$$::jsonb,
  'A sufuria is used in the kitchen at home, a chalkboard is at school, mangoes are sold at the market, and a syringe is used at the hospital.', 'knowledge', 1, false, 2,
  'lo-2', 'Matches objects to correct places', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000102', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'multiple_choice', 'easy', 'Which object belongs at the hospital?',
  $$["chalkboard", "basket of bananas", "thermometer", "ruler"]$$::jsonb, $$2$$::jsonb,
  'A thermometer measures body temperature, so it belongs at the hospital. A chalkboard and ruler are at school; bananas are at the market.', 'knowledge', 2, false, 1,
  'lo-1', 'Identifies hospital object', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000103', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'true_false', 'easy', 'True or false: A bed can be found both at home and at the hospital.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. People sleep in beds at home, and sick people rest in beds at the hospital.', 'comprehension', 3, false, 1,
  'lo-2', 'Recognises shared objects across places', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000104', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'fill_in_the_blank', 'easy', 'Complete the sentence: The ___ is in the kitchen at home. We cook food in it.',
  $$null$$::jsonb, $$["sufuria", "cooking pot"]$$::jsonb,
  'We cook food in a sufuria (cooking pot) in the kitchen at home.', 'knowledge', 4, false, 1,
  'lo-1', 'Names kitchen object', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000105', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'multiple_choice', 'easy', 'Which describing word describes this object? "The ___ bicycle is new and red."',
  $$["new", "quickly", "yesterday", "sister"]$$::jsonb, $$0$$::jsonb,
  'New describes the bicycle. Quickly is an action word, yesterday is a time word, and sister is a person — none describe the bicycle.', 'comprehension', 5, false, 1,
  'lo-3', 'Chooses describing word', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000106', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'short_answer', 'medium', 'Write a sentence naming an object at the market and describing it. Example shape: The ___ ___ is at the market.',
  $$null$$::jsonb, $$"The fresh tomatoes are at the market."$$::jsonb,
  'A strong answer names a market object, adds a describing word (fresh, ripe, sweet) and gives the place. Any correct sentence of this shape earns the mark.', 'application', 6, false, 2,
  'lo-3', 'Writes object + description + place sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000107', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'multiple_choice', 'medium', 'Rosemary says: "This is a ruler. It is at school." What is she doing?',
  $$["Counting objects", "Naming an object and its place", "Describing the weather", "Asking a question"]$$::jsonb, $$1$$::jsonb,
  'She names the object (a ruler) and says where it belongs (at school) — relating words with objects in the environment.', 'comprehension', 7, false, 1,
  'lo-2', 'Identifies word-object-place relation', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000108', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'fill_in_the_blank', 'medium', 'Complete: A chalkboard, desks and chairs are found at ___.',
  $$null$$::jsonb, $$["school"]$$::jsonb,
  'Chalkboards, desks and chairs are classroom objects, so they are found at school.', 'knowledge', 8, false, 1,
  'lo-2', 'States place of school objects', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000109', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'true_false', 'medium', 'True or false: "The mango is sister." is a correct describing sentence.',
  $$null$$::jsonb, $$false$$::jsonb,
  'False. Sister is a person, not a description of a mango. A describing word tells what the object is like, e.g. sweet, ripe or fresh.', 'analysis', 9, false, 1,
  'lo-3', 'Judges describing sentence correctness', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000110', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000001',
  'matching', 'medium', 'Match each describing word with the object it best describes.',
  $${"premises": [{"id": "p1", "text": "fresh"}, {"id": "p2", "text": "clean"}, {"id": "p3", "text": "hot"}, {"id": "p4", "text": "broken"}], "responses": [{"id": "r1", "text": "desk"}, {"id": "r2", "text": "chair"}, {"id": "r3", "text": "tomatoes"}, {"id": "r4", "text": "food in a sufuria"}]}$$::jsonb, $${"p1": "r3", "p2": "r1", "p3": "r4", "p4": "r2"}$$::jsonb,
  'Fresh describes tomatoes, clean describes a desk, hot describes food in a sufuria, and broken describes a chair.', 'application', 10, false, 2,
  'lo-3', 'Matches describing words to objects', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Vocabulary Around Us"}$$::jsonb,
  'DEMO Std4 English — Vocabulary Around Us',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000201', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'fill_in_the_blank', 'easy', 'Complete: There are ___ many children in our class. (Use many or much.)',
  $$null$$::jsonb, $$["many"]$$::jsonb,
  'Children can be counted one by one, so we use many.', 'knowledge', 1, false, 1,
  'lo-1', 'Chooses many for countable', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000202', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'multiple_choice', 'easy', 'Please drink ___ water. It is hot today.',
  $$["many", "some", "any", "a much"]$$::jsonb, $$1$$::jsonb,
  'We use some in a positive sentence and when offering something. The sentence is an offer/command, so some fits.', 'comprehension', 2, false, 1,
  'lo-2', 'Uses some in positive/offer', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000203', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'multiple_choice', 'easy', 'Do you have ___ sugar?',
  $$["some", "many", "much", "any"]$$::jsonb, $$3$$::jsonb,
  'Questions use any: Do you have any sugar? Some is for positive sentences and offers, not questions.', 'knowledge', 3, false, 1,
  'lo-3', 'Uses any in question', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000204', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'true_false', 'easy', 'True or false: "We do not have many water" is correct English.',
  $$null$$::jsonb, $$false$$::jsonb,
  'False. Water cannot be counted by ones, so we say much water, not many water.', 'comprehension', 4, false, 1,
  'lo-1', 'Distinguishes many/much', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000205', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'matching', 'easy', 'Match each quantity word with its use.',
  $${"premises": [{"id": "p1", "text": "many"}, {"id": "p2", "text": "much"}, {"id": "p3", "text": "some"}, {"id": "p4", "text": "any"}], "responses": [{"id": "r1", "text": "things we cannot count, e.g. much rice"}, {"id": "r2", "text": "things we can count, e.g. many books"}, {"id": "r3", "text": "questions and negatives, e.g. any milk?"}, {"id": "r4", "text": "positive sentences and offers, e.g. some tea"}]}$$::jsonb, $${"p1": "r2", "p2": "r1", "p3": "r4", "p4": "r3"}$$::jsonb,
  'Many = countable (books), much = uncountable (rice), some = positive/offers (some tea), any = questions and negatives (any milk?).', 'knowledge', 5, false, 2,
  'lo-1', 'Matches quantity words to uses', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000206', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'short_answer', 'medium', 'Write a question asking a shopkeeper for bread, using any. Then answer it using some.',
  $$null$$::jsonb, $$"Do you have any bread? Yes, we have some bread."$$::jsonb,
  'Questions take any (Do you have any bread?) and positive answers take some (Yes, we have some bread).', 'application', 6, false, 2,
  'lo-3', 'Writes any question and some answer', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000207', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'multiple_choice', 'medium', 'Which sentence is correct?',
  $$["Do you have some oranges?", "We do not have many water.", "I want any rice.", "There is much rice in the sack."]$$::jsonb, $$3$$::jsonb,
  'Rice is uncountable, so much rice is correct. Questions use any, water takes much, and I want is positive so it takes some, not any.', 'analysis', 7, false, 1,
  'lo-1', 'Selects correct quantity sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000208', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'fill_in_the_blank', 'medium', 'Complete with a negative sentence: We do not have ___ meat today. (Use any or some.)',
  $$null$$::jsonb, $$["any"]$$::jsonb,
  'Negative sentences use any: We do not have any meat today.', 'application', 8, false, 1,
  'lo-3', 'Uses any in negative sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000209', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'true_false', 'medium', 'True or false: "Would you like some tea?" is a correct offer.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. Offers use some: Would you like some tea?', 'comprehension', 9, false, 1,
  'lo-2', 'Recognises some in offers', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000210', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000002',
  'short_answer', 'medium', 'At the market, write one sentence with many and one with much about a shopping basket.',
  $$null$$::jsonb, $$"There are many oranges in the basket. There is much juice in the bottle."$$::jsonb,
  'Oranges can be counted (many oranges); juice cannot be counted by ones (much juice). Both sentences must be complete and correct.', 'application', 10, false, 2,
  'lo-1', 'Writes many and much sentences', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Quantities"}$$::jsonb,
  'DEMO Std4 English — Talking About Quantities',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000301', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'multiple_choice', 'easy', 'The ball is ___ the desk. It is below the desk.',
  $$["on", "under", "near", "over"]$$::jsonb, $$1$$::jsonb,
  'Below something is under. The ball is under the desk.', 'knowledge', 1, false, 1,
  'lo-1', 'Uses under for below', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000302', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'fill_in_the_blank', 'easy', 'Complete: The books are ___ the school bags. (inside a container)',
  $$null$$::jsonb, $$["in"]$$::jsonb,
  'Things inside a container go in the bag: in the school bags.', 'knowledge', 2, false, 1,
  'lo-1', 'Uses in for containers', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000303', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'multiple_choice', 'easy', 'Our sports day is ___ Friday.',
  $$["in", "at", "on", "under"]$$::jsonb, $$2$$::jsonb,
  'Days of the week take on: on Friday.', 'knowledge', 3, false, 1,
  'lo-2', 'Uses on for days', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000304', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'true_false', 'easy', 'True or false: "We eat lunch at noon" uses at correctly.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. Clock times and points like noon take at: at noon, at 7 o''clock.', 'knowledge', 4, false, 1,
  'lo-2', 'Uses at for clock time', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000305', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'matching', 'easy', 'Match each place word with its meaning.',
  $${"premises": [{"id": "p1", "text": "in"}, {"id": "p2", "text": "on"}, {"id": "p3", "text": "under"}, {"id": "p4", "text": "near"}, {"id": "p5", "text": "over"}], "responses": [{"id": "r1", "text": "close to something"}, {"id": "r2", "text": "on top of a surface"}, {"id": "r3", "text": "above something"}, {"id": "r4", "text": "below something"}, {"id": "r5", "text": "inside a closed place or thing"}]}$$::jsonb, $${"p1": "r5", "p2": "r2", "p3": "r4", "p4": "r1", "p5": "r3"}$$::jsonb,
  'In = inside (in the bag), on = on top (on the desk), under = below (under the chair), near = close to (near the door), over = above (over the door).', 'comprehension', 5, false, 2,
  'lo-1', 'Matches place words to meanings', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000306', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'short_answer', 'medium', 'Look at your classroom. Write two sentences saying where two objects are. Use on and near.',
  $$null$$::jsonb, $$"The ruler is on the desk. My bag is near the door."$$::jsonb,
  'Correct answers use on for a surface (on the desk) and near for close to (near the door), with complete sentences.', 'application', 6, false, 2,
  'lo-3', 'Writes place sentences with on and near', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000307', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'fill_in_the_blank', 'medium', 'Complete: We learn English ___ the morning. (Use in, at or on.)',
  $$null$$::jsonb, $$["in"]$$::jsonb,
  'Parts of the day take in: in the morning, in the afternoon, in the evening.', 'comprehension', 7, false, 1,
  'lo-2', 'Uses in for parts of day', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000308', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'multiple_choice', 'medium', 'Which sentence is correct?',
  $$["The book is in the desk top.", "Assembly is in 7:30.", "The clock is over the door.", "We play under Friday."]$$::jsonb, $$2$$::jsonb,
  'Over the door correctly shows above. A book on a desk takes on; clock times take at; days take on, not under.', 'analysis', 8, false, 1,
  'lo-1', 'Selects correct preposition sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000309', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'short_answer', 'medium', 'Write a question asking where a friend''s exercise book is, and answer it using in or under.',
  $$null$$::jsonb, $$"Where is your exercise book? It is in my school bag."$$::jsonb,
  'A correct answer asks with Where and answers with in (inside the bag) or under (below something).', 'application', 9, false, 2,
  'lo-3', 'Writes place question and answer', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000310', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000003',
  'true_false', 'medium', 'True or false: "The children are outside the classroom" is correct.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. Outside means not inside a closed space — the children are not in the classroom.', 'comprehension', 10, false, 1,
  'lo-1', 'Uses outside correctly', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Prepositions of Place and Time"}$$::jsonb,
  'DEMO Std4 English — Prepositions of Place and Time',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000401', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'multiple_choice', 'easy', 'Which is the correct past form of ''eat''?',
  $$["eated", "eating", "ate", "eats"]$$::jsonb, $$2$$::jsonb,
  'Eat is irregular. Its past form is ate, not eated.', 'knowledge', 1, false, 1,
  'lo-1', 'Knows irregular past of eat', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000402', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'fill_in_the_blank', 'easy', 'Complete: Juma ___ his grandmother yesterday. (visit + past)',
  $$null$$::jsonb, $$["visited"]$$::jsonb,
  'Visit is a regular verb, so add -ed: visited.', 'knowledge', 2, false, 1,
  'lo-1', 'Forms regular past with -ed', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000403', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'matching', 'easy', 'Match each verb with its past form.',
  $${"premises": [{"id": "p1", "text": "go"}, {"id": "p2", "text": "play"}, {"id": "p3", "text": "drink"}, {"id": "p4", "text": "see"}], "responses": [{"id": "r1", "text": "played"}, {"id": "r2", "text": "saw"}, {"id": "r3", "text": "drank"}, {"id": "r4", "text": "went"}]}$$::jsonb, $${"p1": "r4", "p2": "r1", "p3": "r3", "p4": "r2"}$$::jsonb,
  'Go → went and see → saw are irregular. Play → played is regular (-ed). Drink → drank is irregular.', 'knowledge', 3, false, 2,
  'lo-1', 'Matches verbs to past forms', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000404', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'multiple_choice', 'easy', 'While I ___ reading, my friend sang.',
  $$["was", "is", "did", "do"]$$::jsonb, $$0$$::jsonb,
  'A background action in the past uses was + verb-ing: I was reading.', 'comprehension', 4, false, 1,
  'lo-2', 'Uses was + verb-ing', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000405', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'true_false', 'easy', 'True or false: "Did you ate lunch?" is correct English.',
  $$null$$::jsonb, $$false$$::jsonb,
  'False. After did, use the base verb: Did you eat lunch?', 'comprehension', 5, false, 1,
  'lo-3', 'Uses base verb after did', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000406', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'short_answer', 'medium', 'Write two sentences about what you did yesterday. Use one regular past verb and one irregular past verb.',
  $$null$$::jsonb, $$"I played football with my friends. I ate sweet potatoes for lunch."$$::jsonb,
  'Played is a regular past (-ed); ate is the irregular past of eat. Both sentences must be complete and in the past tense.', 'application', 6, false, 2,
  'lo-1', 'Writes regular and irregular past sentences', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000407', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'fill_in_the_blank', 'medium', 'Complete: While Mama was cooking, Baraka ___ an orange. (eat + past)',
  $$null$$::jsonb, $$["ate"]$$::jsonb,
  'The background action uses was cooking; the finished action uses the simple past: ate.', 'comprehension', 7, false, 1,
  'lo-2', 'Combines past continuous and simple past', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000408', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'multiple_choice', 'medium', 'Which question about the past is correct?',
  $$["Did you went to Kibaha?", "Did you go to Kibaha?", "Do you went to Kibaha?", "Did you goes to Kibaha?"]$$::jsonb, $$1$$::jsonb,
  'Did + base verb forms past questions: Did you go...? Went after did is wrong.', 'analysis', 8, false, 1,
  'lo-3', 'Selects correct Did question', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000409', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'short_answer', 'medium', 'Write a question with Did about yesterday and answer it truthfully.',
  $$null$$::jsonb, $$"Did you play yesterday? Yes, I played football."$$::jsonb,
  'A correct answer uses Did + base verb in the question and a past-tense answer (played, visited, ate...).', 'application', 9, false, 2,
  'lo-3', 'Writes Did question and past answer', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000410', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000004',
  'multiple_choice', 'medium', '"They ___ reading at noon." Which word fits?',
  $$["was", "is", "were", "did"]$$::jsonb, $$2$$::jsonb,
  'They is plural, so use were + verb-ing for a past background action: They were reading.', 'comprehension', 10, false, 1,
  'lo-2', 'Uses were with plural subject', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Talking About Past Events"}$$::jsonb,
  'DEMO Std4 English — Talking About Past Events',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000501', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'multiple_choice', 'easy', 'I can ___ the sea from the hill. Which word fits?',
  $$["sea", "see", "son", "sun"]$$::jsonb, $$1$$::jsonb,
  'Using your eyes is see. The sea is the big water.', 'knowledge', 1, false, 1,
  'lo-1', 'Chooses see for looking', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000502', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'matching', 'easy', 'Match each word with its meaning.',
  $${"premises": [{"id": "p1", "text": "by"}, {"id": "p2", "text": "bye"}, {"id": "p3", "text": "buy"}, {"id": "p4", "text": "right"}], "responses": [{"id": "r1", "text": "get something by paying"}, {"id": "r2", "text": "correct"}, {"id": "r3", "text": "near"}, {"id": "r4", "text": "goodbye"}]}$$::jsonb, $${"p1": "r3", "p2": "r4", "p3": "r1", "p4": "r2"}$$::jsonb,
  'By = near (by the door), bye = goodbye, buy = get by paying, right = correct.', 'knowledge', 2, false, 2,
  'lo-1', 'Matches homophones to meanings', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000503', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'fill_in_the_blank', 'easy', 'Complete: My ___ is playing in the sun. (male child)',
  $$null$$::jsonb, $$["son"]$$::jsonb,
  'A male child is a son. The sun is the ball in the sky.', 'knowledge', 3, false, 1,
  'lo-1', 'Chooses son for male child', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000504', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'true_false', 'easy', 'True or false: "Hear" and "here" have the same meaning.',
  $$null$$::jsonb, $$false$$::jsonb,
  'False. They sound alike but mean different things: hear = listen with ears; here = this place.', 'comprehension', 4, false, 1,
  'lo-1', 'Distinguishes homophone meanings', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000505', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'multiple_choice', 'easy', 'Please ___ your name on the right side of the paper.',
  $$["right", "sea", "son", "write"]$$::jsonb, $$3$$::jsonb,
  'Putting words on paper is write. Right side describes the correct side.', 'knowledge', 5, false, 1,
  'lo-3', 'Chooses write for putting words', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000506', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'short_answer', 'medium', 'Write one sentence using see, and one using sea. Underline each word.',
  $$null$$::jsonb, $$"I see a boat. The boat is on the sea."$$::jsonb,
  'See means look with the eyes; sea means the big water. Each sentence must use the word correctly.', 'application', 6, false, 2,
  'lo-3', 'Writes see and sea sentences', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000507', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'fill_in_the_blank', 'medium', 'Complete: Stand ___ the door and say ___. (near / goodbye)',
  $$null$$::jsonb, $$["by", "bye"]$$::jsonb,
  'Near is by; goodbye is bye. Both words are needed: by for position, bye for farewell.', 'comprehension', 7, false, 2,
  'lo-2', 'Uses by and bye by meaning', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000508', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'multiple_choice', 'medium', 'Which pair of sentences uses homophones correctly?',
  $$["I can sea the mountain. We swam in the see.", "I can see the mountain. We swam in the sea.", "My sun is strong. The son is hot.", "This weak I feel week."]$$::jsonb, $$1$$::jsonb,
  'See = look, sea = big water. The other options swap meanings or spellings incorrectly.', 'analysis', 8, false, 1,
  'lo-3', 'Selects correct homophone sentences', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000509', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'short_answer', 'medium', 'Choose the correct words and write the sentence: The birds sing over there. Their/There nest is in the tree. I can hear/here them.',
  $$null$$::jsonb, $$"Their nest is in the tree. I can hear them."$$::jsonb,
  'Their shows belonging (the birds'' nest). Hear means listen with ears. There (place) and here (this place) do not fit these meanings.', 'application', 9, false, 2,
  'lo-3', 'Writes correct their/hear sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000510', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000005',
  'true_false', 'medium', 'True or false: "This week I feel weak" uses both words correctly.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. Week = seven days; weak = not strong. Both fit the sentence meanings.', 'comprehension', 10, false, 1,
  'lo-2', 'Uses week and weak correctly', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Words That Sound Alike"}$$::jsonb,
  'DEMO Std4 English — Words That Sound Alike',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000601', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'multiple_choice', 'easy', 'Which sentence is punctuated correctly?',
  $$["i bought mangoes bananas and oranges", "I bought mangoes, bananas and oranges.", "I bought mangoes bananas, and oranges.", "I bought mangoes, bananas, and oranges?"]$$::jsonb, $$1$$::jsonb,
  'Capital letter, commas in the list and a full stop at the end make the sentence correct.', 'knowledge', 1, false, 1,
  'lo-3', 'Uses capitals, commas, full stop', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000602', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'multiple_choice', 'easy', 'I wanted to play football, ___ it rained. Which joining word fits?',
  $$["and", "but", "because", "so"]$$::jsonb, $$1$$::jsonb,
  'Rain stops play — a different idea — so but is correct. And joins similar ideas.', 'comprehension', 2, false, 1,
  'lo-2', 'Chooses but for contrast', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000603', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'fill_in_the_blank', 'easy', 'Complete with a joining word: My friends ___ I walked to school together. (and / but)',
  $$null$$::jsonb, $$["and"]$$::jsonb,
  'Two people doing the same thing together join with and: My friends and I.', 'knowledge', 3, false, 1,
  'lo-2', 'Uses and to join similar ideas', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000604', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'true_false', 'easy', 'True or false: A question mark ends a question.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. Questions end with a question mark: Did you enjoy the lesson?', 'knowledge', 4, false, 1,
  'lo-3', 'Uses question mark', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000605', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'matching', 'easy', 'Match each punctuation mark with its job.',
  $${"premises": [{"id": "p1", "text": "."}, {"id": "p2", "text": ","}, {"id": "p3", "text": "?"}, {"id": "p4", "text": "capital letter"}], "responses": [{"id": "r1", "text": "short pause; separates list items"}, {"id": "r2", "text": "starts a sentence; names people and places"}, {"id": "r3", "text": "ends a sentence"}, {"id": "r4", "text": "ends a question"}]}$$::jsonb, $${"p1": "r3", "p2": "r1", "p3": "r4", "p4": "r2"}$$::jsonb,
  'Full stop ends sentences, comma separates list items, question mark ends questions, capital letters start sentences and name people and places.', 'knowledge', 5, false, 2,
  'lo-3', 'Matches punctuation to jobs', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000606', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'short_answer', 'medium', 'Write a paragraph about your school day. It must contain: and (at least once), but (at least once), a sentence with a comma list, full stops, and a final question.',
  $$null$$::jsonb, $$"I wake up at six and get ready for school. I walked to school with my friends, but we were late today. We learned English, maths, and science. At break time we played football. Did you enjoy your school day too?"$$::jsonb,
  'Full credit needs: and joining similar ideas, but showing a difference, a comma list (English, maths, and science), full stops ending sentences, and a final question with a question mark.', 'application', 6, false, 3,
  'lo-3', 'Writes paragraph with joining and punctuation', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000607', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'multiple_choice', 'medium', 'Which plan order is correct for a school-day paragraph?',
  $$["Feeling → first → best part → next", "Best part → feeling → first → next", "First → next → best part → feeling", "Next → feeling → first → best part"]$$::jsonb, $$2$$::jsonb,
  'A good plan follows the day: first, next, the best part, then how you felt.', 'comprehension', 7, false, 1,
  'lo-1', 'Orders paragraph plan', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000608', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'fill_in_the_blank', 'medium', 'Complete: She bought pens, books, ___ rulers. (add the third item joining word)',
  $$null$$::jsonb, $$["and"]$$::jsonb,
  'In a list of three, and joins the last item: pens, books, and rulers.', 'comprehension', 8, false, 1,
  'lo-3', 'Uses and in comma list', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000609', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'short_answer', 'medium', 'Read this sentence and rewrite it with correct punctuation: zawadi walked to school but she was late',
  $$null$$::jsonb, $$"Zawadi walked to school, but she was late."$$::jsonb,
  'Capital Z starts the sentence, a comma comes before but, and a full stop ends the sentence.', 'application', 9, false, 2,
  'lo-3', 'Repunctuates sentence', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2000000-0000-0000-0000-000000000610', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd0000000-0000-0000-0000-000000000006',
  'true_false', 'medium', 'True or false: "I was happy, but my team lost" uses but correctly.',
  $$null$$::jsonb, $$true$$::jsonb,
  'True. But shows a different or surprising idea: happy, but the team lost.', 'comprehension', 10, false, 1,
  'lo-2', 'Uses but for contrast', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Creative Writing: My School Day"}$$::jsonb,
  'DEMO Std4 English — Creative Writing: My School Day',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000001011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000101',
  'multiple_choice', 'easy', 'Quick check: A chalkboard belongs at ___.',
  $$["home", "school", "the market"]$$::jsonb, $$1$$::jsonb,
  'A chalkboard is a classroom object, so it belongs at school.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Objects at School"}$$::jsonb,
  'DEMO Std4 English — Short: Objects at School',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000001012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000101',
  'fill_in_the_blank', 'easy', 'Quick check: This is a desk. It is at ___.',
  $$null$$::jsonb, $$["school"]$$::jsonb,
  'Desks are school objects: at school.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Objects at School"}$$::jsonb,
  'DEMO Std4 English — Short: Objects at School',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000001021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000102',
  'multiple_choice', 'easy', 'Quick check: Which sentence describes an object?',
  $$["The chair is sister.", "Sit on the chair quickly big.", "The big sufuria is in the kitchen."]$$::jsonb, $$2$$::jsonb,
  'Big describes the sufuria, and the place is given: in the kitchen.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Describing an Object"}$$::jsonb,
  'DEMO Std4 English — Short: Describing an Object',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000001022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000102',
  'fill_in_the_blank', 'easy', 'Quick check: The ___ tomatoes are at the market. (fresh / yesterday)',
  $$null$$::jsonb, $$["fresh"]$$::jsonb,
  'Fresh describes the tomatoes. Yesterday tells when, not what they are like.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Describing an Object"}$$::jsonb,
  'DEMO Std4 English — Short: Describing an Object',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000002011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000201',
  'multiple_choice', 'easy', 'Quick check: There are ___ books on the desk.',
  $$["much", "many", "a much"]$$::jsonb, $$1$$::jsonb,
  'Books can be counted one by one, so many.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Many or Much?"}$$::jsonb,
  'DEMO Std4 English — Short: Many or Much?',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000002012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000201',
  'fill_in_the_blank', 'easy', 'Quick check: Please drink ___ water. (many / much)',
  $$null$$::jsonb, $$["much"]$$::jsonb,
  'Water cannot be counted by ones, so much water.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Many or Much?"}$$::jsonb,
  'DEMO Std4 English — Short: Many or Much?',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000002021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000202',
  'multiple_choice', 'easy', 'Quick check: Do you have ___ oranges?',
  $$["some", "many", "any"]$$::jsonb, $$2$$::jsonb,
  'Questions use any.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Some and Any"}$$::jsonb,
  'DEMO Std4 English — Short: Some and Any',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000002022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000202',
  'fill_in_the_blank', 'easy', 'Quick check: Would you like ___ tea? (some / any)',
  $$null$$::jsonb, $$["some"]$$::jsonb,
  'Offers use some.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Some and Any"}$$::jsonb,
  'DEMO Std4 English — Short: Some and Any',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000003011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000301',
  'multiple_choice', 'easy', 'Quick check: The ball is ___ the desk (below it).',
  $$["on", "under", "in"]$$::jsonb, $$1$$::jsonb,
  'Below is under.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: In, On, Under"}$$::jsonb,
  'DEMO Std4 English — Short: In, On, Under',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000003012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000301',
  'fill_in_the_blank', 'easy', 'Quick check: The books are ___ my bag. (in / on)',
  $$null$$::jsonb, $$["in"]$$::jsonb,
  'Inside a container takes in: in my bag.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: In, On, Under"}$$::jsonb,
  'DEMO Std4 English — Short: In, On, Under',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000003021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000302',
  'multiple_choice', 'easy', 'Quick check: Our sports day is ___ Friday.',
  $$["in", "at", "on"]$$::jsonb, $$2$$::jsonb,
  'Days take on: on Friday.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Days Take On"}$$::jsonb,
  'DEMO Std4 English — Short: Days Take On',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000003022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000302',
  'fill_in_the_blank', 'easy', 'Quick check: We learn ___ the morning. (in / at)',
  $$null$$::jsonb, $$["in"]$$::jsonb,
  'Parts of the day take in: in the morning.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Days Take On"}$$::jsonb,
  'DEMO Std4 English — Short: Days Take On',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000004011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000401',
  'multiple_choice', 'easy', 'Quick check: The past of play is ___.',
  $$["playd", "played", "plays"]$$::jsonb, $$1$$::jsonb,
  'Regular verbs add -ed: played.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Regular Past Verbs"}$$::jsonb,
  'DEMO Std4 English — Short: Regular Past Verbs',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000004012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000401',
  'fill_in_the_blank', 'easy', 'Quick check: Juma ___ his grandmother yesterday. (visit)',
  $$null$$::jsonb, $$["visited"]$$::jsonb,
  'Visit plus -ed equals visited.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Regular Past Verbs"}$$::jsonb,
  'DEMO Std4 English — Short: Regular Past Verbs',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000004021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000402',
  'multiple_choice', 'easy', 'Quick check: The past of go is ___.',
  $$["goed", "going", "went"]$$::jsonb, $$2$$::jsonb,
  'Go is irregular: went.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Irregular Past Verbs"}$$::jsonb,
  'DEMO Std4 English — Short: Irregular Past Verbs',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000004022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000402',
  'fill_in_the_blank', 'easy', 'Quick check: They ___ sweet potatoes. (eat, past)',
  $$null$$::jsonb, $$["ate"]$$::jsonb,
  'Eat is irregular: ate.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '1.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '1.2' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Irregular Past Verbs"}$$::jsonb,
  'DEMO Std4 English — Short: Irregular Past Verbs',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000005011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000501',
  'multiple_choice', 'easy', 'Quick check: I can ___ the mountain.',
  $$["see", "sea", "son"]$$::jsonb, $$0$$::jsonb,
  'Looking with the eyes is see.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: See and Sea"}$$::jsonb,
  'DEMO Std4 English — Short: See and Sea',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000005012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000501',
  'fill_in_the_blank', 'easy', 'Quick check: Ships sail on the ___.',
  $$null$$::jsonb, $$["sea"]$$::jsonb,
  'The big water is the sea.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: See and Sea"}$$::jsonb,
  'DEMO Std4 English — Short: See and Sea',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000005021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000502',
  'multiple_choice', 'easy', 'Quick check: Please ___ your name.',
  $$["right", "write", "sea"]$$::jsonb, $$1$$::jsonb,
  'Putting words on paper is write.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Write and Right"}$$::jsonb,
  'DEMO Std4 English — Short: Write and Right',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000005022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000502',
  'fill_in_the_blank', 'easy', 'Quick check: That answer is ___.',
  $$null$$::jsonb, $$["right"]$$::jsonb,
  'Correct means right.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.1' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Write and Right"}$$::jsonb,
  'DEMO Std4 English — Short: Write and Right',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000006011', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000601',
  'multiple_choice', 'easy', 'Quick check: I wanted to play, ___ it rained.',
  $$["and", "but", "so"]$$::jsonb, $$1$$::jsonb,
  'A different idea takes but.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: And and But"}$$::jsonb,
  'DEMO Std4 English — Short: And and But',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000006012', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000601',
  'fill_in_the_blank', 'easy', 'Quick check: My friends ___ I walked to school.',
  $$null$$::jsonb, $$["and"]$$::jsonb,
  'Together ideas join with and.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: And and But"}$$::jsonb,
  'DEMO Std4 English — Short: And and But',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000006021', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000602',
  'multiple_choice', 'easy', 'Quick check: Which sentence is correct?',
  $$["I bought mangoes, bananas and oranges.", "i bought mangoes bananas and oranges", "I bought mangoes, bananas, and oranges?"]$$::jsonb, $$0$$::jsonb,
  'Capital letter, commas and a full stop.', 'application', 1, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Full Stops and Commas"}$$::jsonb,
  'DEMO Std4 English — Short: Full Stops and Commas',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;

insert into public.question_bank (
  id, country_code, curriculum_id, subject_id, topic_id, grade_id, lesson_id,
  question_type, difficulty_level, question_text, options, correct_answer,
  explanation, cognitive_tier, display_order, is_published, marks,
  learning_outcome_ref, assessment_criteria, curriculum_version_id,
  education_level_id, main_competence_id, specific_competence_id,
  language_code, marking_rubric, source_reference, copyright_notice,
  review_status, version_number
)
select
  'd2010000-0000-0000-0000-000000006022', 'TZ', (select id from public.curricula where country_code='TZ' and code='TIE' limit 1), (select id from public.subjects where code='tie-pri-english-standard4' limit 1),
  (select sc.topic_id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1), (select id from public.education_grades where code='STANDARD_4' limit 1), 'd1000000-0000-0000-0000-000000000602',
  'fill_in_the_blank', 'easy', 'Quick check: School starts at seven___. (full stop or comma)',
  $$null$$::jsonb, $$["."]$$::jsonb,
  'A full stop ends a sentence.', 'application', 2, false, 1,
  'lo-s1', 'Quick check on the Short concept', (select id from public.curriculum_versions where version_code='TIE_PRIMARY_2023' limit 1),
  (select id from public.education_levels where code='PRIMARY' limit 1), (select mc.id from public.curriculum_main_competences mc join public.subjects s on s.id = mc.subject_id where s.code = 'tie-pri-english-standard4' and mc.code = '3.0' limit 1), (select sc.id from public.curriculum_specific_competences sc join public.subjects s on s.id = sc.subject_id where s.code = 'tie-pri-english-standard4' and sc.code = '3.3' limit 1),
  'en', $${"demo": true, "lesson_title": "Short: Full Stops and Commas"}$$::jsonb,
  'DEMO Std4 English — Short: Full Stops and Commas',
  'Original LearnTZ demo content.', 'draft', 1
on conflict (id) do nothing;
-- QUIZZES (6 unpublished answer keys)
insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd0000000-0000-0000-0000-000000000001', 'DEMO Std4 English — Vocabulary Around Us', 60, $$[{"id": "q1", "prompt": "Match each object with the place where it belongs.", "options": null, "correct_index": null, "correct_answer": {"p1": "r1", "p2": "r2", "p3": "r3", "p4": "r4"}, "explanation": "A sufuria is used in the kitchen at home, a chalkboard is at school, mangoes are sold at the market, and a syringe is used at the hospital.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000101"}, {"id": "q2", "prompt": "Which object belongs at the hospital?", "options": ["chalkboard", "basket of bananas", "thermometer", "ruler"], "correct_index": 2, "correct_answer": null, "explanation": "A thermometer measures body temperature, so it belongs at the hospital. A chalkboard and ruler are at school; bananas are at the market.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000102"}, {"id": "q3", "prompt": "True or false: A bed can be found both at home and at the hospital.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. People sleep in beds at home, and sick people rest in beds at the hospital.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000103"}, {"id": "q4", "prompt": "Complete the sentence: The ___ is in the kitchen at home. We cook food in it.", "options": null, "correct_index": null, "correct_answer": ["sufuria", "cooking pot"], "explanation": "We cook food in a sufuria (cooking pot) in the kitchen at home.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000104"}, {"id": "q5", "prompt": "Which describing word describes this object? \"The ___ bicycle is new and red.\"", "options": ["new", "quickly", "yesterday", "sister"], "correct_index": 0, "correct_answer": null, "explanation": "New describes the bicycle. Quickly is an action word, yesterday is a time word, and sister is a person — none describe the bicycle.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000105"}, {"id": "q6", "prompt": "Write a sentence naming an object at the market and describing it. Example shape: The ___ ___ is at the market.", "options": null, "correct_index": null, "correct_answer": "The fresh tomatoes are at the market.", "explanation": "A strong answer names a market object, adds a describing word (fresh, ripe, sweet) and gives the place. Any correct sentence of this shape earns the mark.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000106"}, {"id": "q7", "prompt": "Rosemary says: \"This is a ruler. It is at school.\" What is she doing?", "options": ["Counting objects", "Naming an object and its place", "Describing the weather", "Asking a question"], "correct_index": 1, "correct_answer": null, "explanation": "She names the object (a ruler) and says where it belongs (at school) — relating words with objects in the environment.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000107"}, {"id": "q8", "prompt": "Complete: A chalkboard, desks and chairs are found at ___.", "options": null, "correct_index": null, "correct_answer": ["school"], "explanation": "Chalkboards, desks and chairs are classroom objects, so they are found at school.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000108"}, {"id": "q9", "prompt": "True or false: \"The mango is sister.\" is a correct describing sentence.", "options": null, "correct_index": null, "correct_answer": false, "explanation": "False. Sister is a person, not a description of a mango. A describing word tells what the object is like, e.g. sweet, ripe or fresh.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000109"}, {"id": "q10", "prompt": "Match each describing word with the object it best describes.", "options": null, "correct_index": null, "correct_answer": {"p1": "r3", "p2": "r1", "p3": "r4", "p4": "r2"}, "explanation": "Fresh describes tomatoes, clean describes a desk, hot describes food in a sufuria, and broken describes a chair.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000110"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd0000000-0000-0000-0000-000000000002', 'DEMO Std4 English — Talking About Quantities', 60, $$[{"id": "q1", "prompt": "Complete: There are ___ many children in our class. (Use many or much.)", "options": null, "correct_index": null, "correct_answer": ["many"], "explanation": "Children can be counted one by one, so we use many.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000201"}, {"id": "q2", "prompt": "Please drink ___ water. It is hot today.", "options": ["many", "some", "any", "a much"], "correct_index": 1, "correct_answer": null, "explanation": "We use some in a positive sentence and when offering something. The sentence is an offer/command, so some fits.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000202"}, {"id": "q3", "prompt": "Do you have ___ sugar?", "options": ["some", "many", "much", "any"], "correct_index": 3, "correct_answer": null, "explanation": "Questions use any: Do you have any sugar? Some is for positive sentences and offers, not questions.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000203"}, {"id": "q4", "prompt": "True or false: \"We do not have many water\" is correct English.", "options": null, "correct_index": null, "correct_answer": false, "explanation": "False. Water cannot be counted by ones, so we say much water, not many water.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000204"}, {"id": "q5", "prompt": "Match each quantity word with its use.", "options": null, "correct_index": null, "correct_answer": {"p1": "r2", "p2": "r1", "p3": "r4", "p4": "r3"}, "explanation": "Many = countable (books), much = uncountable (rice), some = positive/offers (some tea), any = questions and negatives (any milk?).", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000205"}, {"id": "q6", "prompt": "Write a question asking a shopkeeper for bread, using any. Then answer it using some.", "options": null, "correct_index": null, "correct_answer": "Do you have any bread? Yes, we have some bread.", "explanation": "Questions take any (Do you have any bread?) and positive answers take some (Yes, we have some bread).", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000206"}, {"id": "q7", "prompt": "Which sentence is correct?", "options": ["Do you have some oranges?", "We do not have many water.", "I want any rice.", "There is much rice in the sack."], "correct_index": 3, "correct_answer": null, "explanation": "Rice is uncountable, so much rice is correct. Questions use any, water takes much, and I want is positive so it takes some, not any.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000207"}, {"id": "q8", "prompt": "Complete with a negative sentence: We do not have ___ meat today. (Use any or some.)", "options": null, "correct_index": null, "correct_answer": ["any"], "explanation": "Negative sentences use any: We do not have any meat today.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000208"}, {"id": "q9", "prompt": "True or false: \"Would you like some tea?\" is a correct offer.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. Offers use some: Would you like some tea?", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000209"}, {"id": "q10", "prompt": "At the market, write one sentence with many and one with much about a shopping basket.", "options": null, "correct_index": null, "correct_answer": "There are many oranges in the basket. There is much juice in the bottle.", "explanation": "Oranges can be counted (many oranges); juice cannot be counted by ones (much juice). Both sentences must be complete and correct.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000210"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000003', 'd0000000-0000-0000-0000-000000000003', 'DEMO Std4 English — Prepositions of Place and Time', 60, $$[{"id": "q1", "prompt": "The ball is ___ the desk. It is below the desk.", "options": ["on", "under", "near", "over"], "correct_index": 1, "correct_answer": null, "explanation": "Below something is under. The ball is under the desk.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000301"}, {"id": "q2", "prompt": "Complete: The books are ___ the school bags. (inside a container)", "options": null, "correct_index": null, "correct_answer": ["in"], "explanation": "Things inside a container go in the bag: in the school bags.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000302"}, {"id": "q3", "prompt": "Our sports day is ___ Friday.", "options": ["in", "at", "on", "under"], "correct_index": 2, "correct_answer": null, "explanation": "Days of the week take on: on Friday.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000303"}, {"id": "q4", "prompt": "True or false: \"We eat lunch at noon\" uses at correctly.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. Clock times and points like noon take at: at noon, at 7 o'clock.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000304"}, {"id": "q5", "prompt": "Match each place word with its meaning.", "options": null, "correct_index": null, "correct_answer": {"p1": "r5", "p2": "r2", "p3": "r4", "p4": "r1", "p5": "r3"}, "explanation": "In = inside (in the bag), on = on top (on the desk), under = below (under the chair), near = close to (near the door), over = above (over the door).", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000305"}, {"id": "q6", "prompt": "Look at your classroom. Write two sentences saying where two objects are. Use on and near.", "options": null, "correct_index": null, "correct_answer": "The ruler is on the desk. My bag is near the door.", "explanation": "Correct answers use on for a surface (on the desk) and near for close to (near the door), with complete sentences.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000306"}, {"id": "q7", "prompt": "Complete: We learn English ___ the morning. (Use in, at or on.)", "options": null, "correct_index": null, "correct_answer": ["in"], "explanation": "Parts of the day take in: in the morning, in the afternoon, in the evening.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000307"}, {"id": "q8", "prompt": "Which sentence is correct?", "options": ["The book is in the desk top.", "Assembly is in 7:30.", "The clock is over the door.", "We play under Friday."], "correct_index": 2, "correct_answer": null, "explanation": "Over the door correctly shows above. A book on a desk takes on; clock times take at; days take on, not under.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000308"}, {"id": "q9", "prompt": "Write a question asking where a friend's exercise book is, and answer it using in or under.", "options": null, "correct_index": null, "correct_answer": "Where is your exercise book? It is in my school bag.", "explanation": "A correct answer asks with Where and answers with in (inside the bag) or under (below something).", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000309"}, {"id": "q10", "prompt": "True or false: \"The children are outside the classroom\" is correct.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. Outside means not inside a closed space — the children are not in the classroom.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000310"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000004', 'd0000000-0000-0000-0000-000000000004', 'DEMO Std4 English — Talking About Past Events', 60, $$[{"id": "q1", "prompt": "Which is the correct past form of 'eat'?", "options": ["eated", "eating", "ate", "eats"], "correct_index": 2, "correct_answer": null, "explanation": "Eat is irregular. Its past form is ate, not eated.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000401"}, {"id": "q2", "prompt": "Complete: Juma ___ his grandmother yesterday. (visit + past)", "options": null, "correct_index": null, "correct_answer": ["visited"], "explanation": "Visit is a regular verb, so add -ed: visited.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000402"}, {"id": "q3", "prompt": "Match each verb with its past form.", "options": null, "correct_index": null, "correct_answer": {"p1": "r4", "p2": "r1", "p3": "r3", "p4": "r2"}, "explanation": "Go → went and see → saw are irregular. Play → played is regular (-ed). Drink → drank is irregular.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000403"}, {"id": "q4", "prompt": "While I ___ reading, my friend sang.", "options": ["was", "is", "did", "do"], "correct_index": 0, "correct_answer": null, "explanation": "A background action in the past uses was + verb-ing: I was reading.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000404"}, {"id": "q5", "prompt": "True or false: \"Did you ate lunch?\" is correct English.", "options": null, "correct_index": null, "correct_answer": false, "explanation": "False. After did, use the base verb: Did you eat lunch?", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000405"}, {"id": "q6", "prompt": "Write two sentences about what you did yesterday. Use one regular past verb and one irregular past verb.", "options": null, "correct_index": null, "correct_answer": "I played football with my friends. I ate sweet potatoes for lunch.", "explanation": "Played is a regular past (-ed); ate is the irregular past of eat. Both sentences must be complete and in the past tense.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000406"}, {"id": "q7", "prompt": "Complete: While Mama was cooking, Baraka ___ an orange. (eat + past)", "options": null, "correct_index": null, "correct_answer": ["ate"], "explanation": "The background action uses was cooking; the finished action uses the simple past: ate.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000407"}, {"id": "q8", "prompt": "Which question about the past is correct?", "options": ["Did you went to Kibaha?", "Did you go to Kibaha?", "Do you went to Kibaha?", "Did you goes to Kibaha?"], "correct_index": 1, "correct_answer": null, "explanation": "Did + base verb forms past questions: Did you go...? Went after did is wrong.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000408"}, {"id": "q9", "prompt": "Write a question with Did about yesterday and answer it truthfully.", "options": null, "correct_index": null, "correct_answer": "Did you play yesterday? Yes, I played football.", "explanation": "A correct answer uses Did + base verb in the question and a past-tense answer (played, visited, ate...).", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000409"}, {"id": "q10", "prompt": "\"They ___ reading at noon.\" Which word fits?", "options": ["was", "is", "were", "did"], "correct_index": 2, "correct_answer": null, "explanation": "They is plural, so use were + verb-ing for a past background action: They were reading.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000410"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000005', 'd0000000-0000-0000-0000-000000000005', 'DEMO Std4 English — Words That Sound Alike', 60, $$[{"id": "q1", "prompt": "I can ___ the sea from the hill. Which word fits?", "options": ["sea", "see", "son", "sun"], "correct_index": 1, "correct_answer": null, "explanation": "Using your eyes is see. The sea is the big water.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000501"}, {"id": "q2", "prompt": "Match each word with its meaning.", "options": null, "correct_index": null, "correct_answer": {"p1": "r3", "p2": "r4", "p3": "r1", "p4": "r2"}, "explanation": "By = near (by the door), bye = goodbye, buy = get by paying, right = correct.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000502"}, {"id": "q3", "prompt": "Complete: My ___ is playing in the sun. (male child)", "options": null, "correct_index": null, "correct_answer": ["son"], "explanation": "A male child is a son. The sun is the ball in the sky.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000503"}, {"id": "q4", "prompt": "True or false: \"Hear\" and \"here\" have the same meaning.", "options": null, "correct_index": null, "correct_answer": false, "explanation": "False. They sound alike but mean different things: hear = listen with ears; here = this place.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000504"}, {"id": "q5", "prompt": "Please ___ your name on the right side of the paper.", "options": ["right", "sea", "son", "write"], "correct_index": 3, "correct_answer": null, "explanation": "Putting words on paper is write. Right side describes the correct side.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000505"}, {"id": "q6", "prompt": "Write one sentence using see, and one using sea. Underline each word.", "options": null, "correct_index": null, "correct_answer": "I see a boat. The boat is on the sea.", "explanation": "See means look with the eyes; sea means the big water. Each sentence must use the word correctly.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000506"}, {"id": "q7", "prompt": "Complete: Stand ___ the door and say ___. (near / goodbye)", "options": null, "correct_index": null, "correct_answer": ["by", "bye"], "explanation": "Near is by; goodbye is bye. Both words are needed: by for position, bye for farewell.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000507"}, {"id": "q8", "prompt": "Which pair of sentences uses homophones correctly?", "options": ["I can sea the mountain. We swam in the see.", "I can see the mountain. We swam in the sea.", "My sun is strong. The son is hot.", "This weak I feel week."], "correct_index": 1, "correct_answer": null, "explanation": "See = look, sea = big water. The other options swap meanings or spellings incorrectly.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000508"}, {"id": "q9", "prompt": "Choose the correct words and write the sentence: The birds sing over there. Their/There nest is in the tree. I can hear/here them.", "options": null, "correct_index": null, "correct_answer": "Their nest is in the tree. I can hear them.", "explanation": "Their shows belonging (the birds' nest). Hear means listen with ears. There (place) and here (this place) do not fit these meanings.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000509"}, {"id": "q10", "prompt": "True or false: \"This week I feel weak\" uses both words correctly.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. Week = seven days; weak = not strong. Both fit the sentence meanings.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000510"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000006', 'd0000000-0000-0000-0000-000000000006', 'DEMO Std4 English — Creative Writing: My School Day', 60, $$[{"id": "q1", "prompt": "Which sentence is punctuated correctly?", "options": ["i bought mangoes bananas and oranges", "I bought mangoes, bananas and oranges.", "I bought mangoes bananas, and oranges.", "I bought mangoes, bananas, and oranges?"], "correct_index": 1, "correct_answer": null, "explanation": "Capital letter, commas in the list and a full stop at the end make the sentence correct.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000601"}, {"id": "q2", "prompt": "I wanted to play football, ___ it rained. Which joining word fits?", "options": ["and", "but", "because", "so"], "correct_index": 1, "correct_answer": null, "explanation": "Rain stops play — a different idea — so but is correct. And joins similar ideas.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000602"}, {"id": "q3", "prompt": "Complete with a joining word: My friends ___ I walked to school together. (and / but)", "options": null, "correct_index": null, "correct_answer": ["and"], "explanation": "Two people doing the same thing together join with and: My friends and I.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000603"}, {"id": "q4", "prompt": "True or false: A question mark ends a question.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. Questions end with a question mark: Did you enjoy the lesson?", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000604"}, {"id": "q5", "prompt": "Match each punctuation mark with its job.", "options": null, "correct_index": null, "correct_answer": {"p1": "r3", "p2": "r1", "p3": "r4", "p4": "r2"}, "explanation": "Full stop ends sentences, comma separates list items, question mark ends questions, capital letters start sentences and name people and places.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000605"}, {"id": "q6", "prompt": "Write a paragraph about your school day. It must contain: and (at least once), but (at least once), a sentence with a comma list, full stops, and a final question.", "options": null, "correct_index": null, "correct_answer": "I wake up at six and get ready for school. I walked to school with my friends, but we were late today. We learned English, maths, and science. At break time we played football. Did you enjoy your school day too?", "explanation": "Full credit needs: and joining similar ideas, but showing a difference, a comma list (English, maths, and science), full stops ending sentences, and a final question with a question mark.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000606"}, {"id": "q7", "prompt": "Which plan order is correct for a school-day paragraph?", "options": ["Feeling → first → best part → next", "Best part → feeling → first → next", "First → next → best part → feeling", "Next → feeling → first → best part"], "correct_index": 2, "correct_answer": null, "explanation": "A good plan follows the day: first, next, the best part, then how you felt.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000607"}, {"id": "q8", "prompt": "Complete: She bought pens, books, ___ rulers. (add the third item joining word)", "options": null, "correct_index": null, "correct_answer": ["and"], "explanation": "In a list of three, and joins the last item: pens, books, and rulers.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000608"}, {"id": "q9", "prompt": "Read this sentence and rewrite it with correct punctuation: zawadi walked to school but she was late", "options": null, "correct_index": null, "correct_answer": "Zawadi walked to school, but she was late.", "explanation": "Capital Z starts the sentence, a comma comes before but, and a full stop ends the sentence.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000609"}, {"id": "q10", "prompt": "True or false: \"I was happy, but my team lost\" uses but correctly.", "options": null, "correct_index": null, "correct_answer": true, "explanation": "True. But shows a different or surprising idea: happy, but the team lost.", "demo": true, "question_key": "d2000000-0000-0000-0000-000000000610"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000101', 'DEMO Std4 English — Short: Objects at School', 60, $$[{"id": "q1", "prompt": "Quick check: A chalkboard belongs at ___.", "options": ["home", "school", "the market"], "correct_index": 1, "correct_answer": null, "explanation": "A chalkboard is a classroom object, so it belongs at school.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000001011"}, {"id": "q2", "prompt": "Quick check: This is a desk. It is at ___.", "options": null, "correct_index": null, "correct_answer": ["school"], "explanation": "Desks are school objects: at school.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000001012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000102', 'DEMO Std4 English — Short: Describing an Object', 60, $$[{"id": "q1", "prompt": "Quick check: Which sentence describes an object?", "options": ["The chair is sister.", "Sit on the chair quickly big.", "The big sufuria is in the kitchen."], "correct_index": 2, "correct_answer": null, "explanation": "Big describes the sufuria, and the place is given: in the kitchen.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000001021"}, {"id": "q2", "prompt": "Quick check: The ___ tomatoes are at the market. (fresh / yesterday)", "options": null, "correct_index": null, "correct_answer": ["fresh"], "explanation": "Fresh describes the tomatoes. Yesterday tells when, not what they are like.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000001022"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000201', 'DEMO Std4 English — Short: Many or Much?', 60, $$[{"id": "q1", "prompt": "Quick check: There are ___ books on the desk.", "options": ["much", "many", "a much"], "correct_index": 1, "correct_answer": null, "explanation": "Books can be counted one by one, so many.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000002011"}, {"id": "q2", "prompt": "Quick check: Please drink ___ water. (many / much)", "options": null, "correct_index": null, "correct_answer": ["much"], "explanation": "Water cannot be counted by ones, so much water.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000002012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000202', 'DEMO Std4 English — Short: Some and Any', 60, $$[{"id": "q1", "prompt": "Quick check: Do you have ___ oranges?", "options": ["some", "many", "any"], "correct_index": 2, "correct_answer": null, "explanation": "Questions use any.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000002021"}, {"id": "q2", "prompt": "Quick check: Would you like ___ tea? (some / any)", "options": null, "correct_index": null, "correct_answer": ["some"], "explanation": "Offers use some.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000002022"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000301', 'DEMO Std4 English — Short: In, On, Under', 60, $$[{"id": "q1", "prompt": "Quick check: The ball is ___ the desk (below it).", "options": ["on", "under", "in"], "correct_index": 1, "correct_answer": null, "explanation": "Below is under.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000003011"}, {"id": "q2", "prompt": "Quick check: The books are ___ my bag. (in / on)", "options": null, "correct_index": null, "correct_answer": ["in"], "explanation": "Inside a container takes in: in my bag.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000003012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000302', 'DEMO Std4 English — Short: Days Take On', 60, $$[{"id": "q1", "prompt": "Quick check: Our sports day is ___ Friday.", "options": ["in", "at", "on"], "correct_index": 2, "correct_answer": null, "explanation": "Days take on: on Friday.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000003021"}, {"id": "q2", "prompt": "Quick check: We learn ___ the morning. (in / at)", "options": null, "correct_index": null, "correct_answer": ["in"], "explanation": "Parts of the day take in: in the morning.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000003022"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000401', 'DEMO Std4 English — Short: Regular Past Verbs', 60, $$[{"id": "q1", "prompt": "Quick check: The past of play is ___.", "options": ["playd", "played", "plays"], "correct_index": 1, "correct_answer": null, "explanation": "Regular verbs add -ed: played.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000004011"}, {"id": "q2", "prompt": "Quick check: Juma ___ his grandmother yesterday. (visit)", "options": null, "correct_index": null, "correct_answer": ["visited"], "explanation": "Visit plus -ed equals visited.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000004012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000402', 'DEMO Std4 English — Short: Irregular Past Verbs', 60, $$[{"id": "q1", "prompt": "Quick check: The past of go is ___.", "options": ["goed", "going", "went"], "correct_index": 2, "correct_answer": null, "explanation": "Go is irregular: went.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000004021"}, {"id": "q2", "prompt": "Quick check: They ___ sweet potatoes. (eat, past)", "options": null, "correct_index": null, "correct_answer": ["ate"], "explanation": "Eat is irregular: ate.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000004022"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000501', 'DEMO Std4 English — Short: See and Sea', 60, $$[{"id": "q1", "prompt": "Quick check: I can ___ the mountain.", "options": ["see", "sea", "son"], "correct_index": 0, "correct_answer": null, "explanation": "Looking with the eyes is see.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000005011"}, {"id": "q2", "prompt": "Quick check: Ships sail on the ___.", "options": null, "correct_index": null, "correct_answer": ["sea"], "explanation": "The big water is the sea.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000005012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000502', 'DEMO Std4 English — Short: Write and Right', 60, $$[{"id": "q1", "prompt": "Quick check: Please ___ your name.", "options": ["right", "write", "sea"], "correct_index": 1, "correct_answer": null, "explanation": "Putting words on paper is write.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000005021"}, {"id": "q2", "prompt": "Quick check: That answer is ___.", "options": null, "correct_index": null, "correct_answer": ["right"], "explanation": "Correct means right.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000005022"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000601', 'DEMO Std4 English — Short: And and But', 60, $$[{"id": "q1", "prompt": "Quick check: I wanted to play, ___ it rained.", "options": ["and", "but", "so"], "correct_index": 1, "correct_answer": null, "explanation": "A different idea takes but.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000006011"}, {"id": "q2", "prompt": "Quick check: My friends ___ I walked to school.", "options": null, "correct_index": null, "correct_answer": ["and"], "explanation": "Together ideas join with and.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000006012"}]$$::jsonb, false)
on conflict (id) do nothing;

insert into public.quizzes (id, lesson_id, title, pass_score_percent, questions, is_published)
values ('d3000000-0000-0000-0000-000000000002', 'd1000000-0000-0000-0000-000000000602', 'DEMO Std4 English — Short: Full Stops and Commas', 60, $$[{"id": "q1", "prompt": "Quick check: Which sentence is correct?", "options": ["I bought mangoes, bananas and oranges.", "i bought mangoes bananas and oranges", "I bought mangoes, bananas, and oranges?"], "correct_index": 0, "correct_answer": null, "explanation": "Capital letter, commas and a full stop.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000006021"}, {"id": "q2", "prompt": "Quick check: School starts at seven___. (full stop or comma)", "options": null, "correct_index": null, "correct_answer": ["."], "explanation": "A full stop ends a sentence.", "demo": true, "question_key": "d2010000-0000-0000-0000-000000006022"}]$$::jsonb, false)
on conflict (id) do nothing;
commit;
