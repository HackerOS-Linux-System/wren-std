import "../hk" for Hk, HkError

var text = "[app]
-> name => demo
-> port => 8080
-> url => http://${app.name}:${app.port}
-> tags => [fast, \"two words\"]
-> db
--> host => localhost
"

var cfg = Hk.parse(text, {"resolve": true})
System.print(cfg.getString("app.url"))          // http://demo:8080
System.print(cfg.get("app.tags[1]"))            // two words
System.print(cfg.keys("app"))                   // [name, port, url, tags, db]

cfg.set("app.db.port", 5432).set("app.debug", false)
System.print(cfg.serialize())

var err = Hk.tryParse("[a]\n-> x\nbroken\n")
if (err is HkError) System.print(err.render("[a]\n-> x\nbroken\n"))
