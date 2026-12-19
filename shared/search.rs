// Keep native paths intact. The results list maps visible rows back to their
// original items, including when two folders contain files of the same name.
#[derive(Default)]
pub struct Files<T> {
    items: Vec<T>,
    names: Vec<String>,
    visible: Vec<usize>,
    query: String,
}
impl<T: PartialEq> Files<T> {
    pub fn total(&self) -> usize {
        self.items.len()
    }
    pub fn len(&self) -> usize {
        self.visible.len()
    }
    pub fn filtered(&self) -> bool {
        !self.query.is_empty()
    }
    pub fn show_search(&self) -> bool {
        self.total() > 4 || self.filtered()
    }
    pub fn get(&self, i: usize) -> Option<&T> {
        self.visible.get(i).map(|&j| &self.items[j])
    }
    pub fn add(&mut self, item: T, name: &str) -> bool {
        if self.items.contains(&item) {
            return false;
        }
        let key = name.to_lowercase();
        if key.contains(&self.query) {
            self.visible.push(self.total())
        }
        self.items.push(item);
        self.names.push(key);
        true
    }
    pub fn search(&mut self, query: &str) {
        self.query = query.to_lowercase();
        self.visible.clear();
        self.visible.extend(
            self.names
                .iter()
                .enumerate()
                .filter(|(_, key)| key.contains(&self.query))
                .map(|(i, _)| i),
        );
    }
    pub fn remove(&mut self, row: usize) {
        if row >= self.len() {
            return;
        }
        let original = self.visible.remove(row);
        self.items.remove(original);
        self.names.remove(original);
        for i in &mut self.visible[row..] {
            *i -= 1
        }
        if self.total() == 0 {
            self.query.clear()
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn filters_without_losing_or_reordering_hidden_items() {
        let mut files = Files::default();
        for (id, name) in [
            "Invoice.pdf",
            "旅行",
            "Résumé.PDF",
            "Draft",
            "Cover.png",
            "Invoice.pdf",
        ]
        .iter()
        .enumerate()
        {
            files.add(id, name);
        }
        assert!(files.show_search());
        files.search(".pDf");
        assert_eq!(files.visible, [0, 2, 5]);
        files.remove(1);
        assert_eq!(files.get(1), Some(&5));
        files.search("missing");
        assert_eq!(files.len(), 0);
        assert_eq!(files.total(), 5);
        files.search("旅行");
        assert_eq!(files.get(0), Some(&1));
        files.remove(0);
        assert!(files.show_search());
        files.search("");
        assert!(!files.show_search());
        assert_eq!(files.items, [0, 3, 4, 5]);
    }
}
