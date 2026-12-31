extends RefCounted
## Curated historical artwork and five original-era silent films. IDs remain stable across previews.
const SCOPE := "retro-rental-demo-v1"
const ATLAS = preload("res://assets/demo/archival_atlas.jpg")
const ROWS := [
  [
    "A Night at Retro Rentals",
    2026,
    "Demo Features",
    "An original animated video-store intermission reel with captions for testing playback and resume."
  ],
  [
    "The Neon Ticket",
    2026,
    "Demo Features",
    "An original motion-graphics short featuring a glowing rental ticket, with descriptive captions."
  ],
  [
    "Closing Time",
    2026,
    "Demo Features",
    "An original animated countdown through a neon-lit evening, with a separate subtitle track."
  ],
  [
    "The General",
    1926,
    "Comedy",
    "A railroad engineer races to recover his beloved locomotive during the Civil War."
  ],
  [
    "Safety Last!",
    1923,
    "Comedy",
    "A department store clerk attempts a spectacular building climb to impress his sweetheart."
  ],
  [
    "Sherlock Jr.",
    1924,
    "Comedy",
    "A projectionist dreams himself into a mystery on the movie screen."
  ],
  [
    "The Gold Rush",
    1925,
    "Comedy",
    "A lonely prospector seeks fortune and companionship in the Yukon."
  ],
  [
    "The Kid",
    1921,
    "Comedy",
    "A tramp takes in an abandoned child and becomes his unlikely guardian."
  ],
  [
    "Seven Chances",
    1925,
    "Comedy",
    "A young man must marry in a hurry to receive an inheritance."
  ],
  [
    "College",
    1927,
    "Comedy",
    "A studious young man tries his hand at athletics."
  ],
  [
    "Steamboat Bill, Jr.",
    1928,
    "Comedy",
    "A young man joins his father on a river steamboat."
  ],
  [
    "The Circus",
    1928,
    "Comedy",
    "A wandering man stumbles into a circus and becomes an accidental star."
  ],
  [
    "Cops",
    1922,
    "Comedy",
    "A series of misunderstandings leaves an unlucky man pursued by policemen."
  ],
  [
    "One Week",
    1920,
    "Comedy",
    "Newlyweds struggle to assemble their improbable kit house."
  ],
  [
    "The Goat",
    1921,
    "Comedy",
    "Mistaken identity sends a hapless fellow into a frantic chase."
  ],
  [
    "The Electric House",
    1922,
    "Comedy",
    "A man attempts to automate a home with unreliable inventions."
  ],
  [
    "The Scarecrow",
    1920,
    "Comedy",
    "Two farmhands compete for the same young woman's affection."
  ],
  [
    "Our Hospitality",
    1923,
    "Comedy",
    "An old family rivalry complicates a young man's visit to the South."
  ],
  [
    "The Freshman",
    1925,
    "Comedy",
    "A college newcomer tries to win over his classmates."
  ],
  [
    "The Kid Brother",
    1927,
    "Comedy",
    "A sheriff's son tries to prove himself to his family."
  ],
  [
    "Girl Shy",
    1924,
    "Comedy",
    "A timid writer hopes to make a romance work in real life."
  ],
  [
    "Speedy",
    1928,
    "Comedy",
    "A young New Yorker helps protect a horse-drawn streetcar."
  ],
  [
    "Why Worry?",
    1923,
    "Comedy",
    "A wealthy hypochondriac finds himself in an unexpected adventure abroad."
  ],
  [
    "The Lost World",
    1925,
    "Adventure",
    "An expedition searches a remote plateau for prehistoric creatures."
  ],
  [
    "The Thief of Bagdad",
    1924,
    "Adventure",
    "A daring thief seeks a princess and a magical prize."
  ],
  [
    "The Mark of Zorro",
    1920,
    "Adventure",
    "A masked hero defends the oppressed in old California."
  ],
  [
    "Robin Hood",
    1922,
    "Adventure",
    "A nobleman becomes an outlaw to oppose a corrupt ruler."
  ],
  [
    "The Three Musketeers",
    1921,
    "Adventure",
    "A young swordsman joins three companions in royal intrigue."
  ],
  [
    "The Black Pirate",
    1926,
    "Adventure",
    "A nobleman infiltrates a pirate crew."
  ],
  [
    "Don Q, Son of Zorro",
    1925,
    "Adventure",
    "The son of a masked hero faces intrigue in Spain."
  ],
  [
    "The Navigator",
    1924,
    "Adventure",
    "Two inexperienced passengers find themselves alone aboard a ship."
  ],
  [
    "The Eagle",
    1925,
    "Adventure",
    "A young officer adopts a secret identity to settle an injustice."
  ],
  [
    "The Gaucho",
    1927,
    "Adventure",
    "A renegade rider faces a conflict over a sacred town."
  ],
  [
    "The Prisoner of Zenda",
    1922,
    "Adventure",
    "A visitor impersonates a king caught in a political conspiracy."
  ],
  [
    "The Sea Beast",
    1926,
    "Adventure",
    "A whaling adventure follows an obsessed sailor."
  ],
  [
    "Nosferatu",
    1922,
    "Horror",
    "A mysterious count brings a shadow of dread to a seaside town."
  ],
  [
    "The Phantom of the Opera",
    1925,
    "Horror",
    "An eerie figure haunts the Paris opera house."
  ],
  [
    "The Cabinet of Dr. Caligari",
    1920,
    "Horror",
    "A carnival exhibition becomes entangled in a series of mysterious deaths."
  ],
  [
    "Dr. Jekyll and Mr. Hyde",
    1920,
    "Horror",
    "A doctor explores the darker side of human nature."
  ],
  [
    "The Man Who Laughs",
    1928,
    "Horror",
    "A carnival performer lives with a cruelly altered appearance."
  ],
  [
    "The Cat and the Canary",
    1927,
    "Horror",
    "Relatives gather in an isolated mansion to hear a will."
  ],
  [
    "The Bat",
    1926,
    "Horror",
    "A mysterious criminal terrorizes visitors to a country house."
  ],
  [
    "The Unknown",
    1927,
    "Horror",
    "A circus performer hides a dangerous secret."
  ],
  [
    "Haxan",
    1922,
    "Horror",
    "An illustrated silent-era exploration of historical beliefs about witchcraft."
  ],
  [
    "The Hunchback of Notre Dame",
    1923,
    "Horror",
    "An outcast bellringer becomes involved in a struggle over a young woman."
  ],
  [
    "Frankenstein",
    1910,
    "Horror",
    "An ambitious student creates a living being with tragic consequences."
  ],
  [
    "Faust",
    1926,
    "Horror",
    "An aging scholar bargains for youth with a sinister stranger."
  ],
  [
    "Metropolis",
    1927,
    "Science Fiction",
    "A futuristic city is divided between wealthy elites and its laborers."
  ],
  [
    "A Trip to the Moon",
    1902,
    "Science Fiction",
    "Astronomers travel to the Moon in a fantastical projectile."
  ],
  [
    "Woman in the Moon",
    1929,
    "Science Fiction",
    "A group journeys to the Moon in search of wealth and discovery."
  ],
  [
    "Aelita",
    1924,
    "Science Fiction",
    "An engineer imagines a journey to Mars and a revolution there."
  ],
  [
    "A Trip to Mars",
    1918,
    "Science Fiction",
    "A crew encounters a peaceful civilization on the red planet."
  ],
  [
    "20,000 Leagues Under the Sea",
    1916,
    "Science Fiction",
    "Explorers encounter Captain Nemo and his remarkable submarine."
  ],
  [
    "The Impossible Voyage",
    1904,
    "Science Fiction",
    "An eccentric expedition travels beyond ordinary terrestrial limits."
  ],
  [
    "The Mechanical Man",
    1921,
    "Science Fiction",
    "A mechanical invention becomes the center of a science-fiction adventure."
  ],
  [
    "The Passion of Joan of Arc",
    1928,
    "Drama",
    "A young woman faces a religious tribunal in fifteenth-century France."
  ],
  [
    "Sunrise",
    1927,
    "Drama",
    "A married couple confronts temptation and finds a chance at reconciliation."
  ],
  [
    "Greed",
    1924,
    "Drama",
    "A sudden windfall strains a marriage and leads to obsession."
  ],
  [
    "Broken Blossoms",
    1919,
    "Drama",
    "Two isolated people find a fragile bond in London's East End."
  ],
  [
    "The Four Horsemen of the Apocalypse",
    1921,
    "Drama",
    "A family divided by war experiences the upheaval of World War I."
  ],
  [
    "The Big Parade",
    1925,
    "Drama",
    "A young American soldier encounters friendship, love and the brutality of war."
  ],
  [
    "Wings",
    1927,
    "Drama",
    "Two young aviators serve in World War I while competing for love."
  ],
  [
    "The Crowd",
    1928,
    "Drama",
    "An ordinary New Yorker strives to build a meaningful life."
  ],
  [
    "The Scarlet Letter",
    1926,
    "Drama",
    "A woman faces public condemnation in colonial New England."
  ],
  [
    "Flesh and the Devil",
    1926,
    "Drama",
    "Friendship is tested by romantic rivalry."
  ],
  [
    "The Joyless Street",
    1925,
    "Drama",
    "Two women's lives unfold amid postwar poverty."
  ],
  [
    "The Last Laugh",
    1924,
    "Drama",
    "An aging hotel doorman struggles after losing his position."
  ],
  [
    "The Divorcee",
    1930,
    "Drama",
    "A marriage is tested by infidelity and changing expectations."
  ],
  [
    "Underworld",
    1927,
    "Drama",
    "A gangster's loyalties are tested when a friend enters his circle."
  ],
  [
    "The Jazz Singer",
    1927,
    "Drama",
    "A young singer pursues a career despite his family's expectations."
  ],
  [
    "The Broadway Melody",
    1929,
    "Drama",
    "Two sisters pursue stage careers and navigate romance."
  ],
  [
    "The Wind",
    1928,
    "Drama",
    "A woman confronts isolation and harsh conditions on the frontier."
  ],
  [
    "Way Down East",
    1920,
    "Drama",
    "A young woman seeks refuge from a painful past."
  ],
  [
    "The Toll of the Sea",
    1922,
    "Drama",
    "A young woman falls in love with an American visitor in China."
  ],
  [
    "The Iron Mask",
    1929,
    "Drama",
    "A seasoned musketeer becomes involved in a royal succession struggle."
  ],
  [
    "The Great Train Robbery",
    1903,
    "Western",
    "A pioneering western follows a train robbery and its aftermath."
  ],
  [
    "The Covered Wagon",
    1923,
    "Western",
    "Pioneers make a difficult journey across the American frontier."
  ],
  [
    "The Iron Horse",
    1924,
    "Western",
    "Railroad builders race to connect the American continent."
  ],
  [
    "The Vanishing American",
    1925,
    "Western",
    "A Native American man navigates conflict and injustice in a changing world."
  ],
  [
    "The Winning of Barbara Worth",
    1926,
    "Western",
    "Engineers and settlers confront desert development and a rivalry."
  ],
  [
    "The Trail of '98",
    1928,
    "Western",
    "Fortune seekers face the harsh conditions of the Klondike gold rush."
  ],
  [
    "The Virginian",
    1929,
    "Western",
    "A ranch foreman navigates friendship, duty and romance."
  ],
  [
    "Tumbleweeds",
    1925,
    "Western",
    "A cowboy joins a land rush and hopes to claim a homestead."
  ],
  [
    "The Great K & A Train Robbery",
    1926,
    "Western",
    "A railroad detective tackles crime on a western line."
  ],
  [
    "The Last Outlaw",
    1927,
    "Western",
    "A western adventure follows conflict and law on the frontier."
  ],
  [
    "The Enchanted Drawing",
    1900,
    "Animation",
    "An artist creates pictures that seem to come alive before the camera."
  ],
  [
    "Humorous Phases of Funny Faces",
    1906,
    "Animation",
    "Chalk drawings transform through early stop-motion animation."
  ],
  [
    "Little Nemo",
    1911,
    "Animation",
    "Winsor McCay brings characters from his comic strips to life."
  ],
  [
    "How a Mosquito Operates",
    1912,
    "Animation",
    "A persistent mosquito pursues an unsuspecting sleeper."
  ],
  [
    "Gertie the Dinosaur",
    1914,
    "Animation",
    "A drawn dinosaur responds to a showman's commands."
  ],
  [
    "The Sinking of the Lusitania",
    1918,
    "Animation",
    "An animated historical account depicts a maritime disaster."
  ],
  [
    "Feline Follies",
    1919,
    "Animation",
    "An animated cat pursues romance and finds trouble."
  ],
  [
    "Dreams of the Rarebit Fiend: The Pet",
    1921,
    "Animation",
    "A strange creature grows to enormous proportions."
  ],
  [
    "Dreams of the Rarebit Fiend: Bug Vaudeville",
    1921,
    "Animation",
    "Insect performers take the stage in a fantastical dream."
  ],
  [
    "The Adventures of Prince Achmed",
    1926,
    "Animation",
    "Silhouette animation brings a magical adventure to life."
  ],
  [
    "Steamboat Willie",
    1928,
    "Animation",
    "A mischievous riverboat crew stars in an early synchronized-sound cartoon."
  ],
  [
    "The Skeleton Dance",
    1929,
    "Animation",
    "Skeletons dance in a nighttime graveyard."
  ],
  [
    "Nanook of the North",
    1922,
    "Documentary",
    "A historical documentary follows life and survival in the Canadian Arctic."
  ],
  [
    "Berlin: Symphony of a Great City",
    1927,
    "Documentary",
    "A day in Berlin is explored through rhythmic documentary images."
  ],
  [
    "Man with a Movie Camera",
    1929,
    "Documentary",
    "A camera explores everyday city life and the process of filmmaking."
  ],
  [
    "Moana",
    1926,
    "Documentary",
    "A documentary portrayal of life in Samoa from the silent era."
  ],
  [
    "Chang: A Drama of the Wilderness",
    1927,
    "Documentary",
    "A family confronts challenges in the forests of Siam."
  ],
  [
    "Rain",
    1929,
    "Documentary",
    "A city is transformed by a passing rainstorm."
  ],
  [
    "Drifters",
    1929,
    "Documentary",
    "A documentary follows fishing crews on the North Sea."
  ],
  [
    "The Great White Silence",
    1924,
    "Documentary",
    "A historical record of an Antarctic expedition."
  ]
]
const COLUMNS := 10
const COVER_W := 144
const COVER_H := 216
const DEMO_ID_START := 900001
const CATALOG_INDICES := [0, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 16, 18, 21, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 45, 46, 48, 50, 51, 52, 55, 56, 57, 58, 59, 60, 61, 62, 63, 67, 68, 69, 70, 72, 73, 75, 76, 78, 80, 81, 85, 86, 87, 88, 89, 90, 91, 95, 96, 97, 99, 100]
const FILM_DURATIONS := {85: 89000, 86: 180000, 45: 726000, 75: 711000, 13: 1466000}
const WATCH_SHELF := "WATCH NOW"

static func scope() -> String:
	return SCOPE.sha256_text()

static func items() -> Array:
	var result: Array = []
	for i in CATALOG_INDICES:
		var row: Array = ROWS[i]
		var playable: bool = i == 0 or FILM_DURATIONS.has(i)
		result.append({"ratingKey": str(DEMO_ID_START + i), "title": row[0], "year": row[1],
			"type": "movie", "_library_type": "movie", "_source_name": "Demo Store",
			"Genre": [{"tag": row[2]}], "summary": row[3], "thumb": "demo-cover:" + str(i),
			"tagline": "Captioned playback test reel" if i == 0 else ("Full archival silent film • Watch now" if playable else "Classic cinema • Browse only"),
			"_demo_playable": playable, "duration": 60000 if i == 0 else int(FILM_DURATIONS.get(i, 0))})
	return result

static func cover(path: String) -> Image:
	if not path.begins_with("demo-cover:"):
		return null
	var value := path.trim_prefix("demo-cover:")
	if not value.is_valid_int():
		return null
	var index := value.to_int()
	if index < 0 or index >= ROWS.size() or str(index) != value:
		return null
	var atlas: Image = ATLAS.get_image()
	return atlas.get_region(Rect2i(index % COLUMNS * COVER_W, int(index / COLUMNS) * COVER_H, COVER_W, COVER_H))
