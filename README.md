# rsslib

Lightweight RSS 2.0 feed generator written in Tcl using NX and tDOM.

rsslib allows you to create, load, update, and save standard RSS 2.0 feeds programmatically.

---

## Features

- Create new RSS 2.0 feeds
- Load existing RSS 2.0 feeds
- Add items with RFC822-compliant dates
- Update channel metadata
- Optional Atom self-link support
- Clean XML output (UTF-8, pretty formatted)
- No external dependencies beyond nx and tdom

---

## Requirements

- Tcl 8.6+
- NX (`package require nx`)
- tDOM (`package require tdom`)

---

## Installation

Clone the repository:

    git clone https://github.com/yourname/rsslib.git

Then in your Tcl script:

    lappend auto_path /path/to/rsslib
    package require rsslib

---

## Quick Example

    package require rsslib

    set rss [::rsslib::Rss new \
        -file "news.xml" \
        -title "My Blog" \
        -link "https://example.com" \
        -description "Latest updates from my blog"]

    $rss add_item \
        -title "First Post" \
        -link "https://example.com/posts/1" \
        -description "This is my first post."

    $rss save

This generates:

    <rss version="2.0">
      <channel>
        <title>My Blog</title>
        <link>https://example.com</link>
        <description>Latest updates from my blog</description>
        <item>
          <title>First Post</title>
          <link>https://example.com/posts/1</link>
          <pubDate>...</pubDate>
        </item>
      </channel>
    </rss>

---

## API Overview

### Create or Load Feed

    ::rsslib::Rss new -file path -title ... -link ... -description ...

If the file exists, it will be loaded.  
If it does not exist, a new RSS 2.0 feed is created.

---

### Add Item

    $rss add_item \
        -title "Title" \
        -link "https://example.com/item" \
        -description "Optional description" \
        -guid "unique-id" \
        -guidIsPermaLink true \
        -author "author@example.com" \
        -categories {News Updates} \
        -comments "https://example.com/comments"

Supported options:

- -title (required)
- -link (required)
- -description
- -pubDateEpoch
- -pubDate
- -guid
- -guidIsPermaLink
- -author
- -categories (list)
- -comments

If no -pubDate is provided, the current time is used.

---

### Update Channel Metadata

    $rss set_channel_meta \
        -title "New Title" \
        -language "en-us" \
        -ttl 60

---

### Atom Self Link (Optional)

    $rss set_atom_self_link "https://example.com/feed.xml"

Adds:

    <atom:link rel="self" type="application/rss+xml" href="..." />

---

### Output

Save to file:

    $rss save

Get XML string:

    set xml [$rss to_xml]


---

## Standards

This library generates RSS 2.0 compliant feeds.

Optional Atom namespace support follows common industry practice.

---

## License

MIT License

---

## Author

Maksym Zinchenko
