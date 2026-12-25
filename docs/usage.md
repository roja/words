# More examples

The [README](../README.md) shows the common calls. The rest of what a sense can tell you is here.
Each command prints the answer under it, against Princeton WordNet 3.0.

## A synset by its id, and the senses it is related to

This is danielrekshan's `synset` method, from his 2012 fork, credit where it's due.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; b = w.find("bat").nouns.first; puts w.synset(b.synset_id).sense_keys.inspect, b.relations(:hypernym).first.destination.words.join(", ")'
```

```text
["bat%1:05:00::", "chiropteran%1:05:00::"]
placental, placental mammal, eutherian, eutherian mammal
```

## How a sense climbs to the root of its tree

Each path down from the root, with how few and how many steps the way up takes. Here the first path of
`dog`, as the first word of each sense.

```sh
ruby -rwords -e 'dog = Words::Wordnet.new.find("dog").nouns.first; puts dog.hypernym_paths.first.map { |sense| sense.words.first }.join(", "), dog.min_depth, dog.max_depth'
```

```text
entity, physical entity, object, whole, living thing, organism, animal, chordate, vertebrate, mammal, placental, carnivore, canine, dog
8
13
```

## How often a word turns up in the tagged corpus

Someone asked for this in 2011. It's `nil` where nothing was recorded.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("mouse").frequency'
```

```text
14
```

## How similar two senses are

Path similarity is one over the shortest path between them plus one, so a sense with itself scores 1.0.
Wu-Palmer is twice the depth of the common ancestor they hang from over the steps each lies below it
added to that depth twice, and Leacock-Chodorow scales the shortest path by the depth of the whole part
of speech's taxonomy. The figures are NLTK's. The first `:lch` call reads the part of speech's data file
once to measure that depth.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; d = w.find("dog").nouns.first; c = w.find("cat").nouns.first; puts d.similarity(c, :path); puts d.similarity(c, :wup); puts d.similarity(c, :lch)'
```

```text
0.2
0.8571428571428571
2.0281482472922856
```

## The sentence frames a verb takes

Each as WordNet writes it, with `----s` where the verb goes, so the caller inflects it. A sense with no
frames answers an empty list.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("chase").verbs.first.frames'
```

```text
Somebody ----s something
Somebody ----s somebody
Something ----s somebody
```
