// animals.cpp - the C++ half of Chapter 11: objects with virtual functions. The reader sees only the stripped binary.
#include <cstdio>

struct Animal {
    int age;
    explicit Animal(int a) : age(a) {}
    virtual ~Animal() {}
    virtual const char *name() const = 0;
    virtual int legs() const { return 4; }
};

struct Dog : Animal {
    explicit Dog(int a) : Animal(a) {}
    const char *name() const override { return "dog"; }
};

struct Bird : Animal {
    int wingspan;
    Bird(int a, int w) : Animal(a), wingspan(w) {}
    const char *name() const override { return "bird"; }
    int legs() const override { return 2; }
};

__attribute__((noinline)) int total_legs(Animal **v, int n)
{
    int t = 0;
    for (int i = 0; i < n; i++)
        t += v[i]->legs();
    return t;
}

int main()
{
    Animal *zoo[3] = {new Dog(3), new Bird(1, 40), new Dog(7)};
    std::printf("legs %d\n", total_legs(zoo, 3));
    for (Animal *a : zoo)
        std::printf("%s %d\n", a->name(), a->age);
    for (Animal *a : zoo)
        delete a;
    return 0;
}
