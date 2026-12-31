from PIL import Image,ImageDraw,ImageFont
import pathlib,json,random,math,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
entries=[]
def add(genre, data):
 for row in data.strip().splitlines():
  year,title,summary=row.split('|',2)
  entries.append([title,int(year),genre,summary])
add('Comedy', '''
1926|The General|A railroad engineer races to recover his beloved locomotive during the Civil War.
1923|Safety Last!|A department store clerk attempts a spectacular building climb to impress his sweetheart.
1924|Sherlock Jr.|A projectionist dreams himself into a mystery on the movie screen.
1925|The Gold Rush|A lonely prospector seeks fortune and companionship in the Yukon.
1921|The Kid|A tramp takes in an abandoned child and becomes his unlikely guardian.
1925|Seven Chances|A young man must marry in a hurry to receive an inheritance.
1927|College|A studious young man tries his hand at athletics.
1928|Steamboat Bill, Jr.|A young man joins his father on a river steamboat.
1928|The Circus|A wandering man stumbles into a circus and becomes an accidental star.
1922|Cops|A series of misunderstandings leaves an unlucky man pursued by policemen.
1920|One Week|Newlyweds struggle to assemble their improbable kit house.
1921|The Goat|Mistaken identity sends a hapless fellow into a frantic chase.
1922|The Electric House|A man attempts to automate a home with unreliable inventions.
1920|The Scarecrow|Two farmhands compete for the same young woman's affection.
1923|Our Hospitality|An old family rivalry complicates a young man's visit to the South.
1925|The Freshman|A college newcomer tries to win over his classmates.
1927|The Kid Brother|A sheriff's son tries to prove himself to his family.
1924|Girl Shy|A timid writer hopes to make a romance work in real life.
1928|Speedy|A young New Yorker helps protect a horse-drawn streetcar.
1923|Why Worry?|A wealthy hypochondriac finds himself in an unexpected adventure abroad.
''')
add('Adventure', '''
1925|The Lost World|An expedition searches a remote plateau for prehistoric creatures.
1924|The Thief of Bagdad|A daring thief seeks a princess and a magical prize.
1920|The Mark of Zorro|A masked hero defends the oppressed in old California.
1922|Robin Hood|A nobleman becomes an outlaw to oppose a corrupt ruler.
1921|The Three Musketeers|A young swordsman joins three companions in royal intrigue.
1926|The Black Pirate|A nobleman infiltrates a pirate crew.
1925|Don Q, Son of Zorro|The son of a masked hero faces intrigue in Spain.
1924|The Navigator|Two inexperienced passengers find themselves alone aboard a ship.
1925|The Eagle|A young officer adopts a secret identity to settle an injustice.
1927|The Gaucho|A renegade rider faces a conflict over a sacred town.
1922|The Prisoner of Zenda|A visitor impersonates a king caught in a political conspiracy.
1926|The Sea Beast|A whaling adventure follows an obsessed sailor.
''')
add('Horror', '''
1922|Nosferatu|A mysterious count brings a shadow of dread to a seaside town.
1925|The Phantom of the Opera|An eerie figure haunts the Paris opera house.
1920|The Cabinet of Dr. Caligari|A carnival exhibition becomes entangled in a series of mysterious deaths.
1920|Dr. Jekyll and Mr. Hyde|A doctor explores the darker side of human nature.
1928|The Man Who Laughs|A carnival performer lives with a cruelly altered appearance.
1927|The Cat and the Canary|Relatives gather in an isolated mansion to hear a will.
1926|The Bat|A mysterious criminal terrorizes visitors to a country house.
1927|The Unknown|A circus performer hides a dangerous secret.
1922|Haxan|An illustrated silent-era exploration of historical beliefs about witchcraft.
1923|The Hunchback of Notre Dame|An outcast bellringer becomes involved in a struggle over a young woman.
1910|Frankenstein|An ambitious student creates a living being with tragic consequences.
1926|Faust|An aging scholar bargains for youth with a sinister stranger.
''')
add('Science Fiction', '''
1927|Metropolis|A futuristic city is divided between wealthy elites and its laborers.
1902|A Trip to the Moon|Astronomers travel to the Moon in a fantastical projectile.
1929|Woman in the Moon|A group journeys to the Moon in search of wealth and discovery.
1924|Aelita|An engineer imagines a journey to Mars and a revolution there.
1918|A Trip to Mars|A crew encounters a peaceful civilization on the red planet.
1916|20,000 Leagues Under the Sea|Explorers encounter Captain Nemo and his remarkable submarine.
1904|The Impossible Voyage|An eccentric expedition travels beyond ordinary terrestrial limits.
1923|The Mechanical Man|A mechanical invention becomes the center of a science-fiction adventure.
''')
# Mechanical Man was released in 1921; fix before use.
entries[-1][1]=1921
add('Drama', '''
1928|The Passion of Joan of Arc|A young woman faces a religious tribunal in fifteenth-century France.
1927|Sunrise|A married couple confronts temptation and finds a chance at reconciliation.
1924|Greed|A sudden windfall strains a marriage and leads to obsession.
1919|Broken Blossoms|Two isolated people find a fragile bond in London's East End.
1921|The Four Horsemen of the Apocalypse|A family divided by war experiences the upheaval of World War I.
1925|The Big Parade|A young American soldier encounters friendship, love and the brutality of war.
1927|Wings|Two young aviators serve in World War I while competing for love.
1928|The Crowd|An ordinary New Yorker strives to build a meaningful life.
1926|The Scarlet Letter|A woman faces public condemnation in colonial New England.
1926|Flesh and the Devil|Friendship is tested by romantic rivalry.
1925|The Joyless Street|Two women's lives unfold amid postwar poverty.
1924|The Last Laugh|An aging hotel doorman struggles after losing his position.
1925|The Street of Sorrow|Lives collide amid economic hardship in Vienna.
1927|Underworld|A gangster's loyalties are tested when a friend enters his circle.
1927|The Jazz Singer|A young singer pursues a career despite his family's expectations.
1929|The Broadway Melody|Two sisters pursue stage careers and navigate romance.
1928|The Wind|A woman confronts isolation and harsh conditions on the frontier.
1920|Way Down East|A young woman seeks refuge from a painful past.
1922|The Toll of the Sea|A young woman falls in love with an American visitor in China.
1929|The Iron Mask|A seasoned musketeer becomes involved in a royal succession struggle.
''')
# The Street of Sorrow is an alternate title of The Joyless Street; replace it.
for e in entries:
 if e[0]=='The Street of Sorrow': e[:]=['The Divorcee',1930,'Drama','A marriage is tested by infidelity and changing expectations.']
add('Western', '''
1903|The Great Train Robbery|A pioneering western follows a train robbery and its aftermath.
1923|The Covered Wagon|Pioneers make a difficult journey across the American frontier.
1924|The Iron Horse|Railroad builders race to connect the American continent.
1925|The Vanishing American|A Native American man navigates conflict and injustice in a changing world.
1926|The Winning of Barbara Worth|Engineers and settlers confront desert development and a rivalry.
1928|The Trail of '98|Fortune seekers face the harsh conditions of the Klondike gold rush.
1929|The Virginian|A ranch foreman navigates friendship, duty and romance.
1925|Tumbleweeds|A cowboy joins a land rush and hopes to claim a homestead.
1926|The Great K & A Train Robbery|A railroad detective tackles crime on a western line.
1927|The Last Outlaw|A western adventure follows conflict and law on the frontier.
''')
add('Animation', '''
1900|The Enchanted Drawing|An artist creates pictures that seem to come alive before the camera.
1906|Humorous Phases of Funny Faces|Chalk drawings transform through early stop-motion animation.
1911|Little Nemo|Winsor McCay brings characters from his comic strips to life.
1912|How a Mosquito Operates|A persistent mosquito pursues an unsuspecting sleeper.
1914|Gertie the Dinosaur|A drawn dinosaur responds to a showman's commands.
1918|The Sinking of the Lusitania|An animated historical account depicts a maritime disaster.
1919|Feline Follies|An animated cat pursues romance and finds trouble.
1921|Dreams of the Rarebit Fiend: The Pet|A strange creature grows to enormous proportions.
1921|Dreams of the Rarebit Fiend: Bug Vaudeville|Insect performers take the stage in a fantastical dream.
1926|The Adventures of Prince Achmed|Silhouette animation brings a magical adventure to life.
1928|Steamboat Willie|A mischievous riverboat crew stars in an early synchronized-sound cartoon.
1929|The Skeleton Dance|Skeletons dance in a nighttime graveyard.
''')
add('Documentary', '''
1922|Nanook of the North|A historical documentary follows life and survival in the Canadian Arctic.
1927|Berlin: Symphony of a Great City|A day in Berlin is explored through rhythmic documentary images.
1929|Man with a Movie Camera|A camera explores everyday city life and the process of filmmaking.
1926|Moana|A documentary portrayal of life in Samoa from the silent era.
1928|Chang: A Drama of the Wilderness|A family confronts challenges in the forests of Siam.
1929|Rain|A city is transformed by a passing rainstorm.
1929|Drifters|A documentary follows fishing crews on the North Sea.
1927|The Great White Silence|A historical record of an Antarctic expedition.
''')
for e in entries:
 if e[0]=='Chang: A Drama of the Wilderness':e[1]=1927
 if e[0]=='The Great White Silence':e[1]=1924
# Original samples are clearly distinguished from historical browse-only titles.
samples=[['A Night at Retro Rentals',2026,'Demo Features','An original animated video-store intermission reel with captions for testing playback and resume.'],['The Neon Ticket',2026,'Demo Features','An original motion-graphics short featuring a glowing rental ticket, with descriptive captions.'],['Closing Time',2026,'Demo Features','An original animated countdown through a neon-lit evening, with a separate subtitle track.']]
entries=samples+entries
assert len({x[0] for x in entries})==len(entries)
# Data in a GDScript constant, imported as an ordinary script resource.
gd='extends RefCounted\n## Original artwork and summaries. Historic titles are browse-only.\nconst SCOPE := "retro-rental-demo-v1"\nconst ATLAS = preload("res://assets/demo/poster_atlas.png")\nconst ROWS := '+json.dumps(entries,ensure_ascii=False,indent=2)+'\n'
gd+='''const COLUMNS := 10
const COVER_W := 144
const COVER_H := 216
const DEMO_ID_START := 900001

static func scope() -> String:
	return SCOPE.sha256_text()

static func items() -> Array:
	var result: Array = []
	for i in ROWS.size():
		var row: Array = ROWS[i]
		var playable := i < 3
		result.append({"ratingKey": str(DEMO_ID_START + i), "title": row[0], "year": row[1],
			"type": "movie", "_library_type": "movie", "_source_name": "Demo Store",
			"Genre": [{"tag": row[2]}], "summary": row[3], "thumb": "demo-cover:" + str(i),
			"tagline": "Original playable sample" if playable else "Classic cinema • Browse only",
			"_demo_playable": playable, "duration": 60000 if playable else 0})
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
'''
(root/'scripts/demo_catalog.gd').write_text(gd)
palette={'Comedy':('#f3b562','#382642','#fdf2cb'),'Adventure':('#ba6246','#233d50','#ffe3b7'),'Horror':('#9b253c','#17121e','#f4dcc9'),'Science Fiction':('#55b8c6','#101c3a','#e5edc5'),'Drama':('#a25478','#302037','#ffedc9'),'Western':('#c78f4a','#3c2b24','#fbe8bc'),'Animation':('#e4866e','#21435a','#fff2b6'),'Documentary':('#79a18b','#24364b','#f1ecd4'),'Demo Features':('#b969c7','#172544','#fff0ad')}
font='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
regular='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
W,H=144,216
atlas=Image.new('RGB',(W*10, H*math.ceil(len(entries)/10)), '#101d32')
for i,(title,year,genre,summary) in enumerate(entries):
 bright,dark,cream=palette[genre];rng=random.Random(i*197+91)
 im=Image.new('RGB',(W,H),dark);d=ImageDraw.Draw(im)
 d.rectangle((4,4,W-5,H-5),outline=bright,width=2)
 d.rectangle((8,8,W-9,32),fill=bright)
 f=ImageFont.truetype(font,8);d.text((W/2,20),genre.upper(),font=f,fill=dark,anchor='mm')
 # Original geometric film-era artwork, unique per title; no copied poster elements.
 cx,cy=72,77
 if genre in ['Science Fiction','Demo Features']:
  for k in range(12):
   x=rng.randrange(13,131);y=rng.randrange(38,119);d.ellipse((x,y,x+2,y+2),fill=cream)
  d.ellipse((37,44,108,115),outline=bright,width=5);d.arc((20,60,124,99),0,360,fill=cream,width=3)
 elif genre=='Western':
  d.ellipse((80,40,117,77),fill=bright);d.polygon([(9,113),(43,58),(68,98),(92,64),(135,113)],fill=bright);d.polygon([(13,116),(54,87),(79,115),(100,85),(133,116)],fill=cream)
 elif genre=='Horror':
  d.ellipse((36,42,108,114),fill=bright);d.polygon([(12,119),(27,76),(47,89),(69,47),(85,90),(105,63),(133,119)],fill=dark);d.line((16,117,130,117),fill=cream,width=2)
 else:
  for k in range(5):
   x=25+k*22; y=rng.randrange(45,75);d.polygon([(x-18,116),(x,y),(x+15,116)],fill=bright if k%2==0 else cream)
  d.ellipse((54,51,90,87),fill=dark,outline=cream,width=2)
 d.line((12,124,132,124),fill=bright,width=2)
 for sz in range(18,8,-1):
  f=ImageFont.truetype(font,sz);lines=[];line=''
  for word in title.upper().split():
   cand=(line+' '+word).strip()
   if d.textlength(cand,font=f)>120 and line: lines.append(line);line=word
   else:line=cand
  lines.append(line)
  if len(lines)*(sz+2)<=66 and max(d.textlength(x,font=f) for x in lines)<=120:break
 yy=130+(66-len(lines)*(sz+2))//2
 for line in lines:
  d.text((W/2,yy),line,font=f,fill=cream,anchor='mt'); yy+=sz+2
 d.text((W/2,203),str(year)+'  •  '+('PLAY' if i<3 else 'CLASSIC'),font=ImageFont.truetype(regular,9),fill=bright,anchor='mm')
 atlas.paste(im,((i%10)*W,(i//10)*H))
atlas.quantize(colors=96).save(root/'assets/demo/poster_atlas.png',optimize=True)
