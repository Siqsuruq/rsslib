# rss_lib.tcl
# Requires: tdom, nx
package require nx
package require tdom
package provide rsslib 1.0.1

namespace eval ::rsslib {
    namespace export rfc822_now rfc822 Rss
}

# Helper: RFC822 date (GMT)
proc ::rsslib::rfc822_now {} {
    clock format [clock seconds] -format "%a, %d %b %Y %H:%M:%S GMT" -gmt true
}

# Helper: RFC822 format for given epoch (or now if empty)
proc ::rsslib::rfc822 {epoch} {
    if {$epoch eq ""} { return [::rsslib::rfc822_now] }
    clock format $epoch -format "%a, %d %b %Y %H:%M:%S GMT" -gmt true
}

nx::Class create ::rsslib::Rss {
    # ------------ Channel properties ------------
    :property {file ""}                    ;# path to rss.xml
    :property {title  ""}                  ;# required for new feeds
    :property {link   ""}                  ;# required for new feeds
    :property {description ""}             ;# required for new feeds
    :property {language "en-us"}
    :property {generator "rsslib.tcl"}
    :property {docs "https://validator.w3.org/feed/docs/rss2.html"}
    :property {managingEditor ""}
    :property {webMaster ""}
    :property {ttl ""}                     ;# minutes
    :property {atomSelfHref ""}            ;# optional Atom self-link <atom:link rel="self"...>

    # ------------ internals ------------
    :property doc ""       ;# tdom document
    :property root ""      ;# <rss>
    :property channel ""   ;# <channel>
    :property {loaded 0}   ;# whether we loaded from disk

    :public method init {} {
        if {${:file} eq ""} {
            error "Rss.init: property 'file' must be set (path to rss.xml)"
        }
        if {[file exists ${:file}] && [file size ${:file}] > 0} {
            :load_existing
            set :loaded 1
        } else {
            if {${:title} eq "" || ${:link} eq "" || ${:description} eq ""} {
                error "Rss.init: title/link/description are required to create a new feed"
            }
            :create_new
            set :loaded 0
        }
    }

    # Create new RSS 2.0 skeleton
    : method create_new {} {
        set d [dom createDocument rss]
        set root [$d documentElement]
        $root setAttribute version "2.0"
        
        # We'll add atom ns only if/when used
        set :doc $d
        set :root $root

        set ch [${:doc} createElement channel]
        ${:root} appendChild $ch
        set :channel $ch

        :set_channel_meta -title ${:title} -link ${:link} -description ${:description} -language ${:language} -generator ${:generator} -docs ${:docs}
        :_upsert_text lastBuildDate [::rsslib::rfc822_now]
        if {${:ttl} ne ""} { :_upsert_text ttl ${:ttl} }
        if {${:managingEditor} ne ""} { :_upsert_text managingEditor ${:managingEditor} }
        if {${:webMaster} ne ""} { :_upsert_text webMaster ${:webMaster} }
        if {${:atomSelfHref} ne ""} { :set_atom_self_link ${:atomSelfHref} }
    }

    # Load existing feed (be tolerant about namespaces)
        :method load_existing {} {
            set f [open ${:file} r]
            set xml [read $f]
            close $f
			if {[catch {dom parse $xml} d]} {
				error "Rss.load_existing: failed to parse ${:file}: $d"
			}
            set d [dom parse $xml]
            set :doc $d
            set :root [$d documentElement]

            if {[${:root} nodeName] ne "rss"} {
                error "Rss.load_existing: expected <rss> root, got <[${:root} nodeName]>"
            }

            set ch [${:root} selectNodes {channel[1]}]
            if {$ch eq ""} { error "Rss.load_existing: missing <channel>" }
            set :channel [lindex $ch 0]
        }

    # Public: set/update channel metadata
    :public method set_channel_meta {args} {
        # switches: -title -link -description -language -generator -docs -managingEditor -webMaster -ttl -atomSelfHref
        set known {-title -link -description -language -generator -docs -managingEditor -webMaster -ttl -atomSelfHref}
        foreach {k v} $args {
            if {$k ni $known} { error "Unknown option $k" }
        }
        array set kv $args
        if {[info exists kv(-title)]}           { :_upsert_text title           $kv(-title) }
        if {[info exists kv(-link)]}            { :_upsert_text link            $kv(-link) }
        if {[info exists kv(-description)]}     { :_upsert_text description     $kv(-description) }
        if {[info exists kv(-language)]}        { :_upsert_text language        $kv(-language) }
        if {[info exists kv(-generator)]}       { :_upsert_text generator       $kv(-generator) }
        if {[info exists kv(-docs)]}            { :_upsert_text docs            $kv(-docs) }
        if {[info exists kv(-managingEditor)]}  { :_upsert_text managingEditor  $kv(-managingEditor) }
        if {[info exists kv(-webMaster)]}       { :_upsert_text webMaster       $kv(-webMaster) }
        if {[info exists kv(-ttl)]}             { :_upsert_text ttl             $kv(-ttl) }
        if {[info exists kv(-atomSelfHref)]}    { :set_atom_self_link           $kv(-atomSelfHref) }

        :_touch_last_build
    }

    # Public: set <image>
    :public method set_image {url title link} {
        set imgNodes [${:channel} selectNodes {*[local-name()='image']}]
        if {$imgNodes eq ""} {
            set img [${:doc} createElement image]
            ${:channel} appendChild $img
        } else {
            set img [lindex $imgNodes 0]
            :_clear_children $img
        }
        foreach {tag val} {url $url title $title link $link} {
            set el [${:doc} createElement $tag]
            $el appendChild [${:doc} createTextNode $val]
            $img appendChild $el
        }
        :_touch_last_build
    }


    # Public: add an item
    # Options:
    #   -title -link -description -pubDateEpoch -pubDate -guid -guidIsPermaLink -author -categories {cat1 cat2 ...} -comments
    # Notes:
    #   * Either -pubDate or -pubDateEpoch (epoch) can be given; defaults to now.
    #   * If -guid given, deduplicate (don’t insert a second item with same guid).
    #   * -description is plain text; pass already-escaped or wrap HTML yourself if desired.
    :public method add_item {args} {
        set defaults {
            -title "" -link "" -description "" -pubDate "" -pubDateEpoch "" -guid "" -guidIsPermaLink "" -author "" -categories {} -comments ""
        }
        array set opt $defaults
        array set opt $args

        if {$opt(-title) eq "" || $opt(-link) eq ""} {
            error "add_item: -title and -link are required"
        }

        if {$opt(-guid) ne ""} {
            # dedupe by guid
            set exists [${:channel} selectNodes [format {*[local-name()='item']/*[local-name()='guid'][text()=%s]} [list $opt(-guid)]]]
            if {$exists ne ""} {
                return ;# silently skip duplicate
            }
        }

        set item [${:doc} createElement item]

        :_append_text $item title       $opt(-title)
        :_append_text $item link        $opt(-link)
        if {$opt(-description) ne ""} {
            # plain text; if you want CDATA HTML, wrap it yourself before passing.
            :_append_text $item description $opt(-description)
        }

        # pubDate
        set pd $opt(-pubDate)
        if {$pd eq ""} {
            set pd [::rsslib::rfc822 $opt(-pubDateEpoch)]
        }
        :_append_text $item pubDate $pd

        # guid
        if {$opt(-guid) ne ""} {
            set g [${:doc} createElement guid]
            if {$opt(-guidIsPermaLink) ne ""} {
                $g setAttribute isPermaLink $opt(-guidIsPermaLink)
            }
            $g appendChild [${:doc} createTextNode $opt(-guid)]
            $item appendChild $g
        }

        # author
        if {$opt(-author) ne ""} {
            :_append_text $item author $opt(-author)
        }

        # comments url
        if {$opt(-comments) ne ""} {
            :_append_text $item comments $opt(-comments)
        }

        # categories
        foreach cat $opt(-categories) {
            :_append_text $item category $cat
        }

        ${:channel} appendChild $item
        :_touch_last_build
    }

    # Public: write to file
    :public method save {{path ""}} {
        if {$path eq ""} { set path ${:file} }
        # Add a newline/pretty print for readability
        set xml [${:doc} asXML -indent 2]
        set d [file dirname $path]
        if {![file isdirectory $d]} { file mkdir $d }
        set f [open $path w]
        fconfigure $f -encoding utf-8 -translation lf
        puts $f $xml
        close $f
        return $path
    }

    # Public: return XML string
    :public method to_xml {} {
        return [${:doc} asXML -indent 2]
    }

    # Public: set/update Atom self link
    :public method set_atom_self_link {href} {
        # Add xmlns:atom on <rss> if missing
        if {![${:root} getAttribute xmlns:atom] eq ""} {
            ${:root} setAttribute xmlns:atom "http://www.w3.org/2005/Atom"
        }
        # remove old if exists
        set olds [${:channel} selectNodes {*[local-name()='link' and namespace-uri()='http://www.w3.org/2005/Atom' and @rel='self']}]
        foreach n $olds { ${:channel} removeChild $n }
        set al [${:doc} createElementNS "http://www.w3.org/2005/Atom" "atom:link"]
        $al setAttribute rel "self"
        $al setAttribute type "application/rss+xml"
        $al setAttribute href $href
        ${:channel} appendChild $al
        set :atomSelfHref $href
        :_touch_last_build
    }

    # ------------- helpers -------------
    : method _touch_last_build {} {
        :_upsert_text lastBuildDate [::rsslib::rfc822_now]
    }

    : method _clear_children {node} {
        while {[$node hasChildNodes]} {
            $node removeChild [$node firstChild]
        }
    }

    : method _upsert_text {name value} {
        set nodes [${:channel} selectNodes [format {*[local-name()='%s']} $name]]
        if {$nodes eq ""} {
            :_append_text ${:channel} $name $value
        } else {
            set n [lindex $nodes 0]
            :_clear_children $n
            $n appendChild [${:doc} createTextNode $value]
        }
    }

    : method _append_text {parent name value} {
        set el [${:doc} createElement $name]
        $el appendChild [${:doc} createTextNode $value]
        $parent appendChild $el
    }
}
