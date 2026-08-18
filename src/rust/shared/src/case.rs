//! Identifier case conversions shared across codegen targets.

pub fn to_upper_camel(s: &str) -> String {
    let mut out = String::new();
    let mut capitalize = true;
    for c in s.chars() {
        if c == '_' || c == '-' {
            capitalize = true;
        } else if capitalize {
            out.extend(c.to_uppercase());
            capitalize = false;
        } else {
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn single_word_lowercase() {
        assert_eq!(to_upper_camel("door"), "Door");
    }

    #[test]
    fn snake_case() {
        assert_eq!(to_upper_camel("front_door"), "FrontDoor");
    }

    #[test]
    fn kebab_case() {
        assert_eq!(to_upper_camel("front-door-bell"), "FrontDoorBell");
    }
}
