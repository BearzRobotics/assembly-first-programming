// shapes.cpp - the C++ of Chapter 5: a class with virtual functions, new and delete, and a function that uses them.
#include <cstdio>

class Shape {
public:
    Shape(int id) : id_(id) {}
    virtual ~Shape() {}
    virtual double area() const = 0;
    int id() const { return id_; }
private:
    int id_;
};

class Circle : public Shape {
public:
    Circle(int id, double r) : Shape(id), r_(r) {}
    double area() const override { return 3.0 * r_ * r_; }
private:
    double r_;
};

class Rect : public Shape {
public:
    Rect(int id, double w, double h) : Shape(id), w_(w), h_(h) {}
    double area() const override { return w_ * h_; }
private:
    double w_, h_;
};

__attribute__((noinline)) double total_area(Shape **v, int n)
{
    double sum = 0;
    for (int i = 0; i < n; i++)
        sum += v[i]->area();
    return sum;
}

int main()
{
    Shape *v[2] = {new Circle(1, 2.0), new Rect(2, 3.0, 4.0)};
    std::printf("total %.1f\n", total_area(v, 2));
    for (int i = 0; i < 2; i++)
        delete v[i];
    return 0;
}
