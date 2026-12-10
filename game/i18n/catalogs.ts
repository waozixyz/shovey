import game_en from "../../src/locales/en.txt";
import game_cs from "../../src/locales/cs.txt";
import game_de from "../../src/locales/de.txt";
import game_es from "../../src/locales/es.txt";
import game_fr from "../../src/locales/fr.txt";
import game_id from "../../src/locales/id.txt";
import game_it from "../../src/locales/it.txt";
import game_ja from "../../src/locales/ja.txt";
import game_ko from "../../src/locales/ko.txt";
import game_pt from "../../src/locales/pt.txt";
import game_ru from "../../src/locales/ru.txt";
import game_zh from "../../src/locales/zh.txt";
import editor_en from "../../src/editor/locales/en.txt";
import editor_cs from "../../src/editor/locales/cs.txt";
import editor_de from "../../src/editor/locales/de.txt";
import editor_es from "../../src/editor/locales/es.txt";
import editor_fr from "../../src/editor/locales/fr.txt";
import editor_id from "../../src/editor/locales/id.txt";
import editor_it from "../../src/editor/locales/it.txt";
import editor_ja from "../../src/editor/locales/ja.txt";
import editor_ko from "../../src/editor/locales/ko.txt";
import editor_pt from "../../src/editor/locales/pt.txt";
import editor_ru from "../../src/editor/locales/ru.txt";
import editor_zh from "../../src/editor/locales/zh.txt";

export function catalog(code: string, editor: boolean): string {
  if (code === "cs") {
    return editor ? editor_cs : game_cs;
  }
  if (code === "de") {
    return editor ? editor_de : game_de;
  }
  if (code === "es") {
    return editor ? editor_es : game_es;
  }
  if (code === "fr") {
    return editor ? editor_fr : game_fr;
  }
  if (code === "id") {
    return editor ? editor_id : game_id;
  }
  if (code === "it") {
    return editor ? editor_it : game_it;
  }
  if (code === "ja") {
    return editor ? editor_ja : game_ja;
  }
  if (code === "ko") {
    return editor ? editor_ko : game_ko;
  }
  if (code === "pt") {
    return editor ? editor_pt : game_pt;
  }
  if (code === "ru") {
    return editor ? editor_ru : game_ru;
  }
  if (code === "zh") {
    return editor ? editor_zh : game_zh;
  }
  return editor ? editor_en : game_en;
}
