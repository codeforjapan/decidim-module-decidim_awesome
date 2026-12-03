import ApiFetcher from "src/decidim/decidim_awesome/awesome_map/api/api_fetcher";

// Elements that start a new line when rendered
const BLOCK_ELEMENTS = "address, article, aside, blockquote, br, caption, dd, details, div, dl, dt, " +
  "fieldset, figcaption, figure, footer, form, h1, h2, h3, h4, h5, h6, header, hr, li, main, nav, " +
  "ol, p, pre, section, summary, table, td, th, tr, ul";

export default class Fetcher {
  constructor(controller) {
    this.controller = controller;
    this.config = {
      length: controller.awesomeMap.config.length || 255
    };
    this.onFinished = () => {};
    this.onNode = () => {};
    this.onCollection = () => {};
    this.hashtags = [];

    this.collection = this.controller.component.type;
    // override in specific components:
    this.query = `query ($id: ID!, $after: String!) {
        component(id: $id) {
          id
          __typename
        }
      }`;
  }

  fetch(after = "") {
    const variables = {
      "id": this.controller.component.id,
      "after": after
    };
    const api = new ApiFetcher(this.query, variables);
    api.fetchAll((result) => {
      if (result) {
        if (!result.component) {
          this.onFinished();
          return;
        }
        const collection = result.component[this.collection];
        collection.edges = collection.edges.filter((edge) => edge.node !== null);
        // console.log("collection", collection)

        collection.edges.forEach((element) => {
          let node = element.node;
          if (!node) {
            return;
          }

          if (node.coordinates && node.coordinates.latitude && node.coordinates.longitude) {
            this.decorateNode(node);
            this.onNode(node)
          }
        });

        this.onCollection(collection);

        if (collection.pageInfo.hasNextPage) {
          this.fetch(collection.pageInfo.endCursor);
        } else {
          this.onFinished();
        }
      }
    });
  }

  decorateNode(node) {
    const body = this.findTranslation(node.body.translations)
    const title = this.findTranslation(node.title.translations);
    // Hashtags were removed in Decidim 0.31, so they are not collected from the texts
    node.hashtags = [];
    node.title.translation = title;
    node.body.translation = this.truncate(this.htmlToText(this.removeHashtags(body)));
    // console.log("decorateNode", node.title.translation, "BODY", body, "translation", node.body.translation, node.hashtags)
    node.link = `${this.controller.component.url}/${node.id}`;
  }

  findTranslation(translations) {
    let lang = document.querySelector("html").getAttribute("lang"),
        text = "";

    translations.forEach((txt) => {
      if (txt.text) {
        if (!text || txt.locale === lang) {
          text = txt.text
        }
      }
    });
    return text;
  }

  collectHashtags(text) {
    let tags = [];
    if (text) {
      const gids = text.match(/gid:\/\/[^\s<&,;]+/g)
      if (gids) {
        tags = gids.filter((gid) => gid.indexOf("/Decidim::Hashtag/") !== -1).map((gid) => {
          const parts = gid.split("/");
          const fromSelector = parts[5].charAt(0) === "_";
          const tag = fromSelector ? parts[5].substr(1) : parts[5]; // eslint-disable-line no-ternary, multiline-ternary
          const name = `#${tag}`;
          const html = `<a href="/search?term=${name}">${name}</a>`;
          const hashtag = {
            color: getComputedStyle(document.documentElement).getPropertyValue("--secondary"),
            gid: gid,
            id: parseInt(parts[4], 10),
            fromSelector: fromSelector,
            tag: tag,
            name: name,
            html: html
          }
          this.hashtags.push(hashtag)
          return hashtag;
        });
      }
    }
    return tags;
  }

  replaceHashtags(txt, hashtags) {
    let text = txt;
    hashtags.forEach((tag) => {
      text = text.replace(tag.gid, tag.name)
    });
    return text;
  }

  removeHashtags(text) {
    return text.replace(/gid:\/\/[^\s<&,;]+/g, "");
  }

  appendHtmlHashtags(txt, tags) {
    let string = tags.reduce((accumulator, tag) => (accumulator
      ? `${accumulator} ${tag.html}`
      : tag.html), "");
    if (string) {
      return `${txt}<p>${string}</p>`;
    }
    return txt;

  }

  // The body is HTML written by participants: read it without running it and keep only the text
  htmlToText(html) {
    const doc = new DOMParser().parseFromString(html, "text/html");
    doc.body.querySelectorAll("script, style, template, noscript").forEach((el) => el.remove());
    doc.body.querySelectorAll(BLOCK_ELEMENTS).forEach((el) => {
      el.before(" ");
      el.after(" ");
    });
    return doc.body.textContent.replace(/[ \t\n\r\f]+/g, " ").trim();
  }

  truncate(text) {
    const chars = Array.from(text);
    if (chars.length <= this.config.length) {
      return text;
    }
    return `${chars.slice(0, this.config.length).join("").trimEnd()}…`;
  }

  formatDateRange(startDate, endDate) {
    // Check if either startDate or endDate is blank
    if (!startDate || !endDate) {
      return "";
    }

    // Convert startDate and endDate to JavaScript Date objects
    const start = new Date(startDate);
    const end = new Date(endDate);

    const date = Intl.DateTimeFormat(window.DecidimAwesome.currentLocale, { // eslint-disable-line new-cap
      year: "numeric",
      month: "short",
      day: "numeric"
    });
    return date.formatRange(start, end);
  }
}
