class Character:
    def __init__(self):
        self.xp = 0
        self.level = 1
        self.name = "Brannoc"
c = Character()
print("fields of the object:", c.__dict__)
print('level is found by NAME at run time: c.__dict__["level"] =', c.__dict__["level"])
