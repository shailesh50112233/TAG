package com.tag.tag

/** Compares names by their consonants, so "राहुल" and "Rahul" are the same. */
object Sound {
    private val hindi = mapOf(
        'क' to "k", 'ख' to "k", 'ग' to "g", 'घ' to "g", 'च' to "c", 'छ' to "c", 'ज' to "j", 'झ' to "j",
        'ट' to "t", 'ठ' to "t", 'ड' to "d", 'ढ' to "d", 'ण' to "n", 'त' to "t", 'थ' to "t", 'द' to "d",
        'ध' to "d", 'न' to "n", 'प' to "p", 'फ' to "f", 'ब' to "b", 'भ' to "b", 'म' to "m", 'य' to "y",
        'र' to "r", 'ल' to "l", 'व' to "v", 'श' to "s", 'ष' to "s", 'स' to "s", 'ह' to "h", 'ं' to "n", 'ँ' to "n")
    private val latin = listOf("sh" to "s", "ch" to "c", "ph" to "f", "kh" to "k", "gh" to "g", "th" to "t",
        "dh" to "d", "bh" to "b", "jh" to "j", "ck" to "k", "x" to "ks", "q" to "k", "w" to "v", "z" to "j")

    fun key(name: String): String {
        var s = name.lowercase()
        latin.forEach { (a, b) -> s = s.replace(a, b) }
        val out = StringBuilder()
        for (ch in s) {
            val c = hindi[ch] ?: if (ch in 'a'..'z' && ch !in "aeiou") ch.toString() else continue
            if (!out.endsWith(c)) out.append(c) // doubled letters count once
        }
        return out.toString()
    }
}
